-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 04_showtime_module_triggers.sql
-- YÊU CẦU: Mục 2.2 (Trigger ràng buộc nghiệp vụ + Trigger tính thuộc tính dẫn xuất)
--
-- Chạy sau file 03 (dùng hàm fn_showtime_sold_seats định nghĩa ở file 03).
-- =============================================================================

-- =============================================================================
-- 0. HÀM DÙNG CHUNG
-- =============================================================================

-- Sức chứa phòng = số ghế còn hoạt động của phòng (bảng seat).
CREATE OR REPLACE FUNCTION fn_room_capacity(p_room_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT FROM seat s WHERE s.room_id = p_room_id AND s.deleted_at IS NULL;
$$;

-- (fn_showtime_sold_seats - số ghế đã bán/giữ của một suất - nằm ở file 03.)

-- =============================================================================
-- MỤC 2.2.1: TRIGGER RÀNG BUỘC NGHIỆP VỤ CHO SHOWTIME
-- -----------------------------------------------------------------------------
-- Các ràng buộc không thể dùng CHECK (phải tra bảng/dòng khác):
--  (a) Hai suất chiếu trong cùng một phòng không được chồng lịch
--      (giữa 2 suất phải cách nhau ít nhất 15 phút để dọn phòng).
--  (b) Phim phải đang hoạt động, suất chiếu không được sớm hơn ngày khởi chiếu của phim;
--      phòng chiếu / rạp phải còn tồn tại và đang hoạt động.
--  (d) Định dạng chiếu (format_id) phải đang áp dụng và nằm trong các định dạng phim hỗ trợ
--      (movie_format). Không truyền format_id thì tự chọn định dạng phụ thu thấp nhất của phim.
--  (c) Suất đã có vé còn hiệu lực thì không được đổi phim / phòng / giờ chiếu / định dạng,
--      không được hủy và không được xóa mềm.
-- Thao tác DML có thể vi phạm:
--   * INSERT showtime;
--   * UPDATE các cột movie_id, room_id, start_time, end_time, format_id (đổi lịch / định dạng);
--   * UPDATE status:      'cancelled' -> upcoming/open/... (mở lại suất đã hủy => lịch có thể
--                         đã bị suất khác chiếm), hoặc -> 'cancelled' khi đã có vé;
--   * UPDATE deleted_at:  xóa mềm suất đã có vé, hoặc khôi phục suất đã xóa mềm
--                         (khôi phục cũng phải kiểm tra lại trùng lịch).
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_trg_showtime_validate()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_movie    RECORD;
    v_room     RECORD;
    v_format   RECORD;
    v_conflict RECORD;
    v_sold     INT;
    v_recheck  BOOLEAN;
    c_buffer   CONSTANT INTERVAL := INTERVAL '15 minutes';
    c_tz       CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
BEGIN
    -- (d) Chưa chọn định dạng: lấy định dạng đang áp dụng có phụ thu thấp nhất mà phim hỗ trợ
    IF NEW.format_id IS NULL THEN
        SELECT mf.format_id INTO NEW.format_id
        FROM movie_format mf JOIN format f ON f.id = mf.format_id
        WHERE mf.movie_id = NEW.movie_id AND f.deleted_at IS NULL AND f.is_active
        ORDER BY f.surcharge, f.format_name
        LIMIT 1;
        IF NEW.format_id IS NULL THEN
            RAISE EXCEPTION 'Phim có id=% chưa được gán định dạng chiếu nào đang áp dụng (movie_format), không thể xếp suất chiếu!',
                NEW.movie_id;
        END IF;
    END IF;

    -- (c) Suất đã có vé
    IF TG_OP = 'UPDATE' THEN
        v_sold := fn_showtime_sold_seats(OLD.id);
        IF v_sold > 0 THEN
            IF NEW.movie_id   IS DISTINCT FROM OLD.movie_id
               OR NEW.format_id  IS DISTINCT FROM OLD.format_id
               OR NEW.room_id    IS DISTINCT FROM OLD.room_id
               OR NEW.start_time IS DISTINCT FROM OLD.start_time
               OR NEW.end_time   IS DISTINCT FROM OLD.end_time THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được đổi phim/phòng/giờ chiếu/định dạng!', OLD.id, v_sold;
            END IF;
            IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước khi hủy suất chiếu!', OLD.id, v_sold;
            END IF;
            IF NEW.deleted_at IS NOT NULL AND OLD.deleted_at IS NULL THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được xóa! Hãy hủy/hoàn vé trước.', OLD.id, v_sold;
            END IF;
        END IF;
    END IF;

    -- Suất đang bị xóa mềm thì không cần kiểm tra lịch / phim / phòng nữa
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- (a), (b) chỉ cần kiểm tra khi thêm mới, khi đổi các cột liên quan,
    -- khi MỞ LẠI suất 'cancelled' hoặc KHÔI PHỤC suất đã xóa mềm.
    v_recheck := TG_OP = 'INSERT';
    IF TG_OP = 'UPDATE' THEN
        v_recheck := NEW.movie_id   IS DISTINCT FROM OLD.movie_id
                  OR NEW.format_id  IS DISTINCT FROM OLD.format_id
                  OR NEW.room_id    IS DISTINCT FROM OLD.room_id
                  OR NEW.start_time IS DISTINCT FROM OLD.start_time
                  OR NEW.end_time   IS DISTINCT FROM OLD.end_time
                  OR (OLD.status = 'cancelled' AND NEW.status <> 'cancelled')
                  OR OLD.deleted_at IS NOT NULL;
    END IF;

    IF v_recheck THEN
        -- (b) phim
        SELECT title, release_date, status::TEXT AS movie_status INTO v_movie
        FROM movie WHERE id = NEW.movie_id AND deleted_at IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Phim có id=% không tồn tại', NEW.movie_id;
        END IF;
        IF v_movie.movie_status NOT IN ('coming_soon', 'now_showing') THEN
            RAISE EXCEPTION 'Phim "%" đang ở trạng thái "%" (ngừng/đã kết thúc chiếu), không thể xếp suất chiếu',
                v_movie.title, v_movie.movie_status;
        END IF;
        IF (NEW.start_time AT TIME ZONE c_tz)::DATE < v_movie.release_date THEN
            RAISE EXCEPTION 'Giờ chiếu % sớm hơn ngày khởi chiếu % của phim "%"',
                to_char(NEW.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                to_char(v_movie.release_date, 'DD/MM/YYYY'), v_movie.title;
        END IF;

        -- (d) định dạng chiếu phải đang áp dụng và được phim hỗ trợ (movie_format)
        SELECT f.format_name, f.is_active, f.deleted_at INTO v_format
        FROM format f WHERE f.id = NEW.format_id;
        IF NOT FOUND OR v_format.deleted_at IS NOT NULL THEN
            RAISE EXCEPTION 'Định dạng chiếu có id=% không tồn tại hoặc đã bị xóa', NEW.format_id;
        END IF;
        IF v_format.is_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Định dạng "%" đang ngừng áp dụng, không thể xếp suất chiếu', v_format.format_name;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM movie_format mf
                       WHERE mf.movie_id = NEW.movie_id AND mf.format_id = NEW.format_id) THEN
            RAISE EXCEPTION 'Phim "%" không hỗ trợ định dạng "%" (định dạng phim hỗ trợ: %)',
                v_movie.title, v_format.format_name,
                COALESCE((SELECT string_agg(f.format_name, ', ' ORDER BY f.surcharge, f.format_name)
                          FROM movie_format mf JOIN format f ON f.id = mf.format_id
                          WHERE mf.movie_id = NEW.movie_id AND f.deleted_at IS NULL AND f.is_active),
                         'chưa có');
        END IF;

        -- (b) phòng chiếu & rạp (kiểm tra cả khi DML trực tiếp, không qua procedure)
        SELECT r.name AS room_name, r.deleted_at AS room_deleted, c.deleted_at AS cinema_deleted,
               c.is_active AS cinema_active INTO v_room
        FROM room r JOIN cinema c ON c.id = r.cinema_id
        WHERE r.id = NEW.room_id;
        IF NOT FOUND OR v_room.room_deleted IS NOT NULL OR v_room.cinema_deleted IS NOT NULL THEN
            RAISE EXCEPTION 'Phòng chiếu có id=% không tồn tại hoặc phòng/rạp đã bị xóa', NEW.room_id;
        END IF;
        IF v_room.cinema_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Rạp của phòng chiếu "%" đang ngừng hoạt động, không thể xếp suất chiếu', v_room.room_name;
        END IF;

        -- (a) trùng lịch phòng (bỏ qua suất đã hủy / đã xóa mềm)
        IF NEW.status <> 'cancelled' THEN
            SELECT s.start_time, s.end_time, m.title AS movie_name INTO v_conflict
            FROM showtime s JOIN movie m ON m.id = s.movie_id
            WHERE s.room_id = NEW.room_id
              AND s.id IS DISTINCT FROM NEW.id
              AND s.deleted_at IS NULL
              AND s.status <> 'cancelled'
              AND s.start_time < NEW.end_time + c_buffer
              AND s.end_time + c_buffer > NEW.start_time
            ORDER BY s.start_time
            LIMIT 1;
            IF FOUND THEN
                RAISE EXCEPTION 'Phòng chiếu đã có suất "%" từ % đến % (cần cách nhau tối thiểu 15 phút) - bị trùng lịch!',
                    v_conflict.movie_name,
                    to_char(v_conflict.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                    to_char(v_conflict.end_time   AT TIME ZONE c_tz, 'HH24:MI');
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_validate ON showtime;
CREATE TRIGGER trg_showtime_validate
BEFORE INSERT OR UPDATE OF movie_id, format_id, room_id, start_time, end_time, status, deleted_at ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_validate();

-- -----------------------------------------------------------------------------
-- (d') Phía MOVIE_FORMAT / FORMAT: không được gỡ định dạng khỏi phim, ngừng áp dụng hoặc xóa
-- mềm một định dạng khi còn suất chiếu chưa diễn ra (upcoming / open / full) dùng định dạng đó.
-- Thao tác DML có thể vi phạm: DELETE / UPDATE (movie_id, format_id) trên movie_format;
-- UPDATE (is_active, deleted_at) trên format.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_movie_format_in_use()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_count  INT;
    v_movie  TEXT;
    v_format TEXT;
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.movie_id = OLD.movie_id AND NEW.format_id = OLD.format_id THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM showtime s
    WHERE s.movie_id = OLD.movie_id AND s.format_id = OLD.format_id
      AND s.deleted_at IS NULL AND s.status IN ('upcoming', 'open', 'full');

    IF v_count > 0 THEN
        SELECT title INTO v_movie FROM movie WHERE id = OLD.movie_id;
        SELECT format_name INTO v_format FROM format WHERE id = OLD.format_id;
        RAISE EXCEPTION 'Không thể gỡ định dạng "%" khỏi phim "%" vì còn % suất chiếu chưa diễn ra dùng định dạng này!',
            v_format, v_movie, v_count;
    END IF;

    RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$$;

DROP TRIGGER IF EXISTS trg_movie_format_in_use ON movie_format;
CREATE TRIGGER trg_movie_format_in_use
BEFORE DELETE OR UPDATE OF movie_id, format_id ON movie_format
FOR EACH ROW EXECUTE FUNCTION fn_trg_movie_format_in_use();

CREATE OR REPLACE FUNCTION fn_trg_format_in_use()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_count INT;
BEGIN
    IF (NEW.is_active IS NOT TRUE AND OLD.is_active IS TRUE)
       OR (NEW.deleted_at IS NOT NULL AND OLD.deleted_at IS NULL) THEN
        SELECT COUNT(*) INTO v_count
        FROM showtime s
        WHERE s.format_id = OLD.id
          AND s.deleted_at IS NULL AND s.status IN ('upcoming', 'open', 'full');

        IF v_count > 0 THEN
            RAISE EXCEPTION 'Không thể ngừng áp dụng hoặc xóa định dạng "%" vì còn % suất chiếu chưa diễn ra dùng định dạng này!',
                OLD.format_name, v_count;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_format_in_use ON format;
CREATE TRIGGER trg_format_in_use
BEFORE UPDATE OF is_active, deleted_at ON format
FOR EACH ROW EXECUTE FUNCTION fn_trg_format_in_use();

-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH THUỘC TÍNH DẪN XUẤT
--   showtime.available_seats (B)  ->  showtime.status 'open'/'upcoming' <-> 'full' (A)
-- -----------------------------------------------------------------------------
-- available_seats = số ghế của phòng - số ghế đã bán/giữ.
-- Trạng thái suất chiếu được suy ra từ available_seats: hết ghế -> 'full',
-- có ghế lại -> trả về đúng trạng thái trước đó (upcoming hoặc open, lưu trong cột
-- status_before_full). Vì A phụ thuộc B nên B được tính TRƯỚC, rồi mới tính A
-- (không giả định available_seats đã có sẵn).
-- DML làm thay đổi giá trị:
--   * showtime  : INSERT, UPDATE room_id            (đổi phòng -> đổi sức chứa)
--   * booking_detail : INSERT, UPDATE status/seat/booking, DELETE (thêm/hủy/đổi ghế)
--   * booking   : UPDATE status/showtime_id/deleted_at (đơn bị hủy, hết hạn, hoàn tiền)
--                 DELETE (xóa đơn -> ON DELETE CASCADE xóa luôn vé của đơn)
--   * seat      : INSERT, DELETE, UPDATE room_id/deleted_at (đổi sức chứa của phòng)
-- =============================================================================

-- Tính A (status) từ B (available_seats): dùng chung cho trigger BEFORE (showtime)
-- và cho hàm tính lại AFTER (booking/seat) để hai nơi không bao giờ lệch quy tắc.
--   upcoming/open + hết ghế  -> full  (ghi nhớ trạng thái cũ)
--   full + có ghế            -> trạng thái ghi nhớ (mặc định open)
--   trạng thái khác full     -> không còn gì phải nhớ
CREATE OR REPLACE FUNCTION fn_derive_showtime_status(
    p_status    showtime_status_enum,
    p_before    showtime_status_enum,
    p_available INT,
    p_capacity  INT,
    OUT o_status showtime_status_enum,
    OUT o_before showtime_status_enum)
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    o_status := p_status;
    o_before := p_before;
    IF p_status IN ('upcoming', 'open') AND p_available = 0 AND p_capacity > 0 THEN
        o_status := 'full';
        o_before := p_status;
    ELSIF p_status = 'full' AND p_available > 0 THEN
        o_status := COALESCE(p_before, 'open');
    END IF;
    IF o_status <> 'full' THEN
        o_before := NULL;
    END IF;
END;
$$;

-- Tính lại cho 1 suất chiếu: bước 1 tính B (available_seats), bước 2 tính A (status)
CREATE OR REPLACE FUNCTION fn_refresh_showtime_seats(p_showtime_id UUID)
RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_room       UUID;
    v_status     showtime_status_enum;
    v_before     showtime_status_enum;
    v_capacity   INT;
    v_sold       INT;
    v_available  INT;
    v_derived    RECORD;
BEGIN
    SELECT room_id, status, status_before_full INTO v_room, v_status, v_before
    FROM showtime WHERE id = p_showtime_id;
    IF NOT FOUND THEN RETURN; END IF;

    -- Bước 1: thuộc tính cơ sở B = available_seats
    v_capacity  := COALESCE(fn_room_capacity(v_room), 0);
    v_sold      := fn_showtime_sold_seats(p_showtime_id);
    v_available := GREATEST(v_capacity - v_sold, 0);

    -- Bước 2: thuộc tính dẫn xuất A = status (chỉ đổi giữa upcoming/open <-> full)
    SELECT * INTO v_derived FROM fn_derive_showtime_status(v_status, v_before, v_available, v_capacity);

    UPDATE showtime
    SET available_seats = v_available, status = v_derived.o_status, status_before_full = v_derived.o_before
    WHERE id = p_showtime_id
      AND (available_seats IS DISTINCT FROM v_available
           OR status <> v_derived.o_status
           OR status_before_full IS DISTINCT FROM v_derived.o_before);
END;
$$;

-- Khi thêm suất / đổi phòng: gán available_seats ban đầu (B) rồi suy ra status (A)
CREATE OR REPLACE FUNCTION fn_trg_showtime_init_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_capacity INT;
    v_derived  RECORD;
BEGIN
    v_capacity := COALESCE(fn_room_capacity(NEW.room_id), 0);
    NEW.available_seats := GREATEST(
        v_capacity - CASE WHEN TG_OP = 'INSERT' THEN 0 ELSE fn_showtime_sold_seats(NEW.id) END, 0);

    SELECT * INTO v_derived
    FROM fn_derive_showtime_status(NEW.status, NEW.status_before_full, NEW.available_seats, v_capacity);
    NEW.status             := v_derived.o_status;
    NEW.status_before_full := v_derived.o_before;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_init_seats ON showtime;
CREATE TRIGGER trg_showtime_init_seats
BEFORE INSERT OR UPDATE OF room_id ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_init_seats();

-- Khi vé (booking_detail) thay đổi.
-- Lưu ý: khi DELETE FROM booking (ON DELETE CASCADE) các booking_detail bị xóa SAU khi
-- dòng booking đã mất, nên SELECT showtime_id bên dưới trả NULL và bước này bỏ qua.
-- Trường hợp đó do trigger trg_booking_delete_seats (ở dưới) đảm nhiệm.
CREATE OR REPLACE FUNCTION fn_trg_booking_detail_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_new UUID;
    v_old UUID;
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        SELECT showtime_id INTO v_new FROM booking WHERE id = NEW.booking_id;
        IF v_new IS NOT NULL THEN PERFORM fn_refresh_showtime_seats(v_new); END IF;
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        SELECT showtime_id INTO v_old FROM booking WHERE id = OLD.booking_id;
        IF v_old IS NOT NULL AND v_old IS DISTINCT FROM v_new THEN
            PERFORM fn_refresh_showtime_seats(v_old);
        END IF;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_detail_seats ON booking_detail;
CREATE TRIGGER trg_booking_detail_seats
AFTER INSERT OR DELETE OR UPDATE OF status, booking_id, seat_id, deleted_at ON booking_detail
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_detail_seats();

-- Khi đơn đặt vé (booking) đổi trạng thái / suất chiếu
CREATE OR REPLACE FUNCTION fn_trg_booking_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM fn_refresh_showtime_seats(NEW.showtime_id);
    IF OLD.showtime_id IS DISTINCT FROM NEW.showtime_id THEN
        PERFORM fn_refresh_showtime_seats(OLD.showtime_id);
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_seats ON booking;
CREATE TRIGGER trg_booking_seats
AFTER UPDATE OF status, showtime_id, deleted_at ON booking
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_seats();

-- Khi XÓA đơn đặt vé (DELETE FROM booking): các booking_detail bị xóa theo (CASCADE) nên
-- phải tính lại ghế trống của suất. Dùng trigger mức STATEMENT với bảng chuyển tiếp
-- (OLD TABLE): nó chạy sau khi toàn bộ dòng booking và vé cascade đã bị xóa, nên
-- fn_refresh_showtime_seats luôn đếm đúng, không phụ thuộc thứ tự chạy trigger/cascade.
CREATE OR REPLACE FUNCTION fn_trg_booking_delete_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_id UUID;
BEGIN
    FOR v_id IN SELECT DISTINCT showtime_id FROM old_bookings WHERE showtime_id IS NOT NULL LOOP
        PERFORM fn_refresh_showtime_seats(v_id);
    END LOOP;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_delete_seats ON booking;
CREATE TRIGGER trg_booking_delete_seats
AFTER DELETE ON booking
REFERENCING OLD TABLE AS old_bookings
FOR EACH STATEMENT EXECUTE FUNCTION fn_trg_booking_delete_seats();

-- Khi ma trận ghế của phòng đổi (thêm / xóa / xóa mềm / chuyển phòng):
-- tính lại cho các suất chưa chiếu của phòng đó
CREATE OR REPLACE FUNCTION fn_trg_seat_capacity()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_room UUID;
    v_id   UUID;
BEGIN
    FOR v_room IN
        SELECT DISTINCT r FROM (VALUES
            (CASE WHEN TG_OP <> 'INSERT' THEN OLD.room_id END),
            (CASE WHEN TG_OP <> 'DELETE' THEN NEW.room_id END)) AS t(r)
        WHERE r IS NOT NULL
    LOOP
        FOR v_id IN
            SELECT id FROM showtime
            WHERE room_id = v_room AND deleted_at IS NULL AND status IN ('upcoming', 'open', 'full')
        LOOP
            PERFORM fn_refresh_showtime_seats(v_id);
        END LOOP;
    END LOOP;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_capacity ON room;            -- bản cũ (nếu có)
DROP FUNCTION IF EXISTS fn_trg_room_capacity();
DROP TRIGGER IF EXISTS trg_seat_capacity ON seat;
CREATE TRIGGER trg_seat_capacity
AFTER INSERT OR DELETE OR UPDATE OF room_id, deleted_at ON seat
FOR EACH ROW EXECUTE FUNCTION fn_trg_seat_capacity();
