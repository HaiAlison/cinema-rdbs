-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 03_showtime_module_procedures.sql
-- YÊU CẦU: Mục 2.1 (CRUD Procedures cho bảng SHOWTIME) & Mục 2.3 (Query Procedures)
--
-- Ghi chú PostgreSQL: PROCEDURE không trả về tập kết quả, nên các "procedure chỉ
-- hiển thị dữ liệu" (2.3) viết bằng FUNCTION ... RETURNS TABLE (tiền tố sp_),
-- gọi bằng SELECT * FROM sp_xxx(...). Insert/Update/Delete (2.1) là PROCEDURE thật (CALL).
-- =============================================================================

-- =============================================================================
-- MỤC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG SHOWTIME
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0a. Số ghế đã bán/giữ của một suất = số booking_detail còn hiệu lực (active/used)
-- thuộc booking confirmed, hoặc pending CÒN HẠN giữ chỗ (expire_at > now()) - cùng quy tắc
-- với trigger chống trùng ghế của module Booking. Đặt ở file 03 (không phải 04) để
-- sp_delete_showtime chạy độc lập được; file 04 (trigger) và 05 (function) dùng lại hàm này.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_showtime_sold_seats(p_showtime_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT
    FROM booking_detail bd
    JOIN booking b ON b.id = bd.booking_id
    WHERE b.showtime_id = p_showtime_id
      AND b.deleted_at IS NULL AND bd.deleted_at IS NULL
      AND bd.status IN ('active', 'used')
      AND (
          b.status = 'confirmed'
          OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
      );
$$;

-- -----------------------------------------------------------------------------
-- 0c. Đóng các suất đã chiếu xong: upcoming/open/full có end_time <= now() -> 'ended'.
-- Không có gì khác tự chuyển suất sang 'ended', nên backend gọi hàm này định kỳ
-- (ShowtimeMaintenanceService). Nếu không, suất cũ kẹt ở 'open' và chặn
-- sp_delete_movie / sp_update_cinema (ngưng rạp) / thống kê.
-- Trả về số suất vừa được đóng.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_close_finished_showtimes()
RETURNS INT
LANGUAGE plpgsql AS $$
DECLARE
    v_count INT;
BEGIN
    UPDATE showtime
    SET status = 'ended', status_before_full = NULL, updated_at = now()
    WHERE deleted_at IS NULL
      AND status IN ('upcoming', 'open', 'full')
      AND end_time <= now();
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- -----------------------------------------------------------------------------
-- 0b. Hàm kiểm tra dữ liệu đầu vào dùng chung cho insert & update.
-- Các quy tắc liên bảng phức tạp (trùng lịch phòng, ngày khởi chiếu...) do trigger
-- trg_showtime_validate (file 04) đảm nhiệm, không lặp lại ở đây.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_check_showtime_input(
    p_movie_id UUID, p_room_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ,
    p_language TEXT, p_subtitle_type TEXT, p_base_price NUMERIC)
RETURNS VOID
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_movie_name   TEXT;
    v_duration     INT;
    v_movie_status TEXT;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phim cho suất chiếu!';
    END IF;
    SELECT title, duration_minutes, status::TEXT INTO v_movie_name, v_duration, v_movie_status
    FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phim có id "%" không tồn tại hoặc đã bị xóa!', p_movie_id;
    END IF;
    IF v_movie_status NOT IN ('coming_soon', 'now_showing') THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" đang ở trạng thái "%" (ngừng/đã kết thúc chiếu), không thể xếp suất chiếu!',
            v_movie_name, v_movie_status;
    END IF;

    IF p_room_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phòng chiếu cho suất chiếu!';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
                   WHERE r.id = p_room_id AND r.deleted_at IS NULL AND c.deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phòng chiếu có id "%" không tồn tại hoặc rạp đã bị xóa!', p_room_id;
    END IF;
    IF EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
               WHERE r.id = p_room_id AND c.is_active = FALSE) THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Rạp của phòng chiếu này đang ngừng hoạt động!';
    END IF;

    IF p_start IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ bắt đầu không được để trống!';
    END IF;
    IF p_end IS NULL AND v_duration > 360 THEN
        -- giờ kết thúc sẽ được tự tính = giờ bắt đầu + thời lượng phim -> kiểm tra trước ở đây
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" dài % phút, vượt quá giới hạn 6 tiếng cho một suất chiếu!', v_movie_name, v_duration;
    END IF;
    IF p_end IS NOT NULL THEN
        IF p_end <= p_start THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc (%) phải sau giờ bắt đầu (%)!', p_end, p_start;
        END IF;
        IF p_end - p_start < v_duration * INTERVAL '1 minute' THEN
            RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu ngắn hơn thời lượng phim "%" (% phút)!', v_movie_name, v_duration;
        END IF;
        IF p_end - p_start > INTERVAL '6 hours' THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Một suất chiếu không được dài quá 6 tiếng!';
        END IF;
    END IF;

    IF p_language IS NULL OR p_language !~ '^[a-z]{2,3}$' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã ngôn ngữ "%" không hợp lệ (ví dụ: vi, en, ko)!', p_language;
    END IF;
    IF p_subtitle_type IS NOT NULL AND p_subtitle_type NOT IN ('subtitled', 'dubbed', 'original') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Kiểu phụ đề "%" không hợp lệ (subtitled / dubbed / original)!', p_subtitle_type;
    END IF;
    IF p_language <> 'vi' AND p_subtitle_type IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phim ngôn ngữ "%" phải chọn kiểu phụ đề / lồng tiếng / tiếng gốc!', p_language;
    END IF;

    IF p_base_price IS NULL OR p_base_price <= 0 OR p_base_price > 1000000 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giá vé cơ bản phải lớn hơn 0 và không vượt quá 1.000.000 VNĐ (nhận được: %)!', p_base_price;
    END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 1. PROCEDURE THÊM SUẤT CHIẾU (sp_insert_showtime)
-- Nếu không truyền giờ kết thúc, tự tính = giờ bắt đầu + thời lượng phim.
-- Suất mới luôn có trạng thái upcoming/open và phải bắt đầu trong tương lai.
-- -----------------------------------------------------------------------------
-- Thêm tham số p_format_id: xóa chữ ký cũ để không tạo overload trùng tên.
DROP PROCEDURE IF EXISTS sp_insert_showtime(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, NUMERIC, TEXT, UUID);

CREATE OR REPLACE PROCEDURE sp_insert_showtime(
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ DEFAULT NULL,
    p_language TEXT DEFAULT 'vi',
    p_subtitle_type TEXT DEFAULT NULL,
    p_base_price NUMERIC DEFAULT 90000,
    p_status TEXT DEFAULT 'upcoming',
    INOUT p_new_id UUID DEFAULT NULL,
    p_format_id UUID DEFAULT NULL       -- NULL: định dạng phụ thu thấp nhất phim hỗ trợ
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_end      TIMESTAMPTZ := p_end_time;
    v_duration INT;
BEGIN
    IF p_start_time IS NOT NULL AND p_start_time <= now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu mới phải bắt đầu trong tương lai (nhận được: %)!', p_start_time;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Suất chiếu mới chỉ được tạo với trạng thái upcoming hoặc open (nhận được: %)!', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);

    IF v_end IS NULL THEN
        SELECT duration_minutes INTO v_duration FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
        v_end := p_start_time + v_duration * INTERVAL '1 minute';
    END IF;

    -- format_id được trigger trg_showtime_validate kiểm tra (phim phải hỗ trợ định dạng)
    INSERT INTO showtime (movie_id, format_id, room_id, start_time, end_time, language, subtitle_type,
                          status, base_price, is_active)
    VALUES (p_movie_id, p_format_id, p_room_id, p_start_time, v_end, p_language,
            p_subtitle_type::showtime_subtitle_type_enum,
            p_status::showtime_status_enum, p_base_price, TRUE)
    RETURNING id INTO p_new_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. PROCEDURE CẬP NHẬT SUẤT CHIẾU (sp_update_showtime)
-- - Không sửa suất đã kết thúc / đã hủy.
-- - Trạng thái "full" do hệ thống tự tính từ số ghế trống nên không được set tay.
--   Nếu suất đang "full" mà người dùng truyền upcoming/open (vd: chỉ sửa giá vé) thì
--   GIỮ NGUYÊN "full" và chỉ ghi nhớ trạng thái muốn quay về khi có ghế trống lại.
-- - Chỉ được đặt "ended" khi suất đã bắt đầu (start_time <= now()).
-- - available_seats/status được trigger trg_showtime_init_seats (file 04) tính lại ngay khi UPDATE
--   (đổi phòng, hoặc set tay upcoming/open khi suất đã hết ghế).
-- - Suất đã có vé: trigger trg_showtime_validate chặn đổi phim/phòng/giờ.
-- -----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_update_showtime(UUID, UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, NUMERIC, TEXT, BOOLEAN);

CREATE OR REPLACE PROCEDURE sp_update_showtime(
    p_id UUID,
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ,
    p_language TEXT,
    p_subtitle_type TEXT,
    p_base_price NUMERIC,
    p_status TEXT,
    p_is_active BOOLEAN DEFAULT TRUE,
    p_format_id UUID DEFAULT NULL   -- NULL: giữ định dạng cũ (đổi phim thì lấy định dạng mặc định của phim mới)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status     showtime_status_enum;
    v_new_status showtime_status_enum;
    v_before     showtime_status_enum;
    v_old_movie  UUID;
    v_old_format UUID;
    v_format     UUID;
BEGIN
    SELECT status, movie_id, format_id INTO v_status, v_old_movie, v_old_format
    FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status IN ('ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu đã ở trạng thái "%" nên không thể chỉnh sửa!', v_status;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open', 'ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái "%" không hợp lệ hoặc do hệ thống tự tính (full)! Chỉ chấp nhận upcoming / open / ended / cancelled.', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);
    IF p_end_time IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc không được để trống khi cập nhật!';
    END IF;
    IF p_status = 'ended' AND p_start_time > now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Không thể đặt trạng thái "ended" cho suất chưa bắt đầu (giờ bắt đầu: %)!', p_start_time;
    END IF;

    v_new_status := p_status::showtime_status_enum;
    v_before     := NULL;
    IF v_status = 'full' AND p_status IN ('upcoming', 'open') THEN
        -- suất đang hết ghế: giữ "full", chỉ nhớ trạng thái sẽ quay về khi có ghế trống
        v_new_status := 'full';
        v_before     := p_status::showtime_status_enum;
    END IF;

    v_format := COALESCE(p_format_id,
                         CASE WHEN p_movie_id = v_old_movie THEN v_old_format END);

    UPDATE showtime
    SET movie_id = p_movie_id, format_id = v_format, room_id = p_room_id,
        start_time = p_start_time, end_time = p_end_time,
        language = p_language, subtitle_type = p_subtitle_type::showtime_subtitle_type_enum,
        base_price = p_base_price, status = v_new_status,
        status_before_full = v_before,
        is_active = COALESCE(p_is_active, TRUE), updated_at = now()
    WHERE id = p_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. PROCEDURE XÓA SUẤT CHIẾU (sp_delete_showtime)
-- MỤC ĐÍCH: Cho phép xóa suất chiếu xếp nhầm / không còn dùng, nhưng không làm mất
-- dữ liệu đặt vé và lịch sử chiếu.
-- KHÔNG cho xóa khi:
--   * Suất đã ở trạng thái ended (cần giữ lịch sử chiếu để thống kê doanh thu).
--   * Suất đã bắt đầu hoặc đã qua giờ chiếu.
--   * Suất còn vé hợp lệ (booking pending/confirmed có ghế active/used): khách đã
--     trả tiền hoặc đang giữ chỗ -> phải hủy/hoàn vé trước.
-- CHO xóa khi: suất chưa chiếu và không có vé hợp lệ. Thực hiện xóa mềm
-- (deleted_at = now()) để các booking cũ vẫn giữ được khóa ngoại.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_delete_showtime(p_id UUID)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status showtime_status_enum;
    v_start  TIMESTAMPTZ;
    v_sold   INT;
BEGIN
    SELECT status, start_time INTO v_status, v_start
    FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status = 'ended' THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã kết thúc, cần giữ lại để thống kê lịch sử!';
    END IF;
    IF v_start <= now() THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã bắt đầu hoặc đã qua giờ chiếu (%)!', v_start;
    END IF;

    v_sold := fn_showtime_sold_seats(p_id);
    IF v_sold > 0 THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước!', v_sold;
    END IF;

    UPDATE showtime SET deleted_at = now(), is_active = FALSE, updated_at = now() WHERE id = p_id;
END;
$$;

-- =============================================================================
-- MỤC 2.3: STORED PROCEDURES CHỈ HIỂN THỊ DỮ LIỆU
-- =============================================================================

-- -----------------------------------------------------------------------------
-- SP 1: sp_search_showtimes — Danh sách suất chiếu
-- JOIN showtime + movie + format + room + cinema, WHERE theo tham số người dùng nhập,
-- ORDER BY theo cột người dùng chọn (danh sách trắng, không ghép chuỗi SQL).
-- Liên quan bảng SHOWTIME của mục 2.1. Tham số NULL = bỏ qua điều kiện đó.
-- Trả kết quả qua INOUT p_refcursor (giống 4 module còn lại):
--   BEGIN; CALL sp_search_showtimes(..., 'cur'); FETCH ALL FROM cur; COMMIT;
-- -----------------------------------------------------------------------------
-- Phiên bản cũ là FUNCTION: xóa đi để tên chỉ còn trỏ tới PROCEDURE.
DROP FUNCTION IF EXISTS sp_search_showtimes(TEXT, UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, NUMERIC);
DROP FUNCTION IF EXISTS sp_stat_showtimes_by_movie(TIMESTAMPTZ, TIMESTAMPTZ, UUID, INT, NUMERIC);
DROP PROCEDURE IF EXISTS sp_search_showtimes(TEXT, UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, NUMERIC, TEXT, TEXT, REFCURSOR);
DROP PROCEDURE IF EXISTS sp_stat_showtimes_by_movie(TIMESTAMPTZ, TIMESTAMPTZ, UUID, INT, NUMERIC, REFCURSOR);

CREATE OR REPLACE PROCEDURE sp_search_showtimes(
    p_keyword    TEXT        DEFAULT NULL,   -- tên phim / rạp / phòng / định dạng, không phân biệt dấu
    p_cinema_id  UUID        DEFAULT NULL,
    p_room_id    UUID        DEFAULT NULL,
    p_from       TIMESTAMPTZ DEFAULT NULL,
    p_to         TIMESTAMPTZ DEFAULT NULL,
    p_status     TEXT        DEFAULT NULL,
    p_max_price  NUMERIC     DEFAULT NULL,
    p_sort_by    TEXT        DEFAULT 'start_time',  -- start_time | movie_name | cinema_name | base_price | available_seats | status
    p_sort_dir   TEXT        DEFAULT 'ASC',         -- ASC | DESC
    INOUT p_refcursor REFCURSOR DEFAULT 'cur_search_showtimes')
LANGUAGE plpgsql AS $$
DECLARE
    v_sort_by  TEXT := lower(COALESCE(NULLIF(btrim(p_sort_by), ''), 'start_time'));
    v_sort_dir TEXT := upper(COALESCE(NULLIF(btrim(p_sort_dir), ''), 'ASC'));
BEGIN
    -- Kiểm tra tham số
    IF v_sort_by NOT IN ('start_time', 'movie_name', 'cinema_name', 'base_price', 'available_seats', 'status') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Không hỗ trợ sắp xếp theo "%" (chỉ nhận: start_time, movie_name, cinema_name, base_price, available_seats, status)!', p_sort_by;
    END IF;
    IF v_sort_dir NOT IN ('ASC', 'DESC') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Chiều sắp xếp "%" không hợp lệ (chỉ nhận ASC hoặc DESC)!', p_sort_dir;
    END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('upcoming', 'open', 'full', 'ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái suất chiếu "%" không hợp lệ (upcoming, open, full, ended, cancelled)!', p_status;
    END IF;
    IF p_from IS NOT NULL AND p_to IS NOT NULL AND p_from >= p_to THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Thời điểm bắt đầu tìm (%) phải trước thời điểm kết thúc (%)!', p_from, p_to;
    END IF;
    IF p_max_price IS NOT NULL AND p_max_price <= 0 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giá vé tối đa phải lớn hơn 0 (nhận được: %)!', p_max_price;
    END IF;

    OPEN p_refcursor FOR
        SELECT s.id AS showtime_id, m.id AS movie_id, m.title::TEXT AS movie_name,
               c.id AS cinema_id, c.name::TEXT AS cinema_name,
               r.id AS room_id, r.name::TEXT AS room_name,
               s.start_time, s.end_time, s.language::TEXT AS language,
               s.subtitle_type::TEXT AS subtitle_type, s.status::TEXT AS status,
               s.base_price, s.available_seats, s.is_active,
               s.format_id, f.format_name::TEXT AS format_name
        FROM showtime s
        JOIN movie  m ON m.id = s.movie_id
        LEFT JOIN format f ON f.id = s.format_id
        JOIN room   r ON r.id = s.room_id
        JOIN cinema c ON c.id = r.cinema_id
        WHERE s.deleted_at IS NULL AND m.deleted_at IS NULL
          AND r.deleted_at IS NULL AND c.deleted_at IS NULL
          AND (public.fn_search_pattern(p_keyword) IS NULL
               OR public.fn_search_norm(m.title)       LIKE public.fn_search_pattern(p_keyword)
               OR public.fn_search_norm(c.name)        LIKE public.fn_search_pattern(p_keyword)
               OR public.fn_search_norm(r.name)        LIKE public.fn_search_pattern(p_keyword)
               OR public.fn_search_norm(f.format_name) LIKE public.fn_search_pattern(p_keyword))
          AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
          AND (p_room_id   IS NULL OR r.id = p_room_id)
          AND (p_from      IS NULL OR s.start_time >= p_from)
          AND (p_to        IS NULL OR s.start_time <  p_to)
          AND (p_status    IS NULL OR s.status::TEXT = p_status)
          AND (p_max_price IS NULL OR s.base_price <= p_max_price)
        ORDER BY
            -- Cột chữ
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'movie_name'  THEN m.title::TEXT END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'movie_name'  THEN m.title::TEXT END DESC,
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'cinema_name' THEN c.name::TEXT  END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'cinema_name' THEN c.name::TEXT  END DESC,
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'status'      THEN s.status::TEXT END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'status'      THEN s.status::TEXT END DESC,
            -- Cột số
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'base_price'      THEN s.base_price END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'base_price'      THEN s.base_price END DESC,
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'available_seats' THEN s.available_seats END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'available_seats' THEN s.available_seats END DESC,
            -- Cột thời gian (mặc định)
            CASE WHEN v_sort_dir = 'ASC'  AND v_sort_by = 'start_time' THEN s.start_time END ASC,
            CASE WHEN v_sort_dir = 'DESC' AND v_sort_by = 'start_time' THEN s.start_time END DESC,
            -- Thứ tự phụ cố định để kết quả ổn định khi trùng giá trị
            s.start_time ASC, c.name ASC, r.name ASC;
END;
$$;

-- -----------------------------------------------------------------------------
-- SP 2: sp_stat_showtimes_by_movie — Thống kê theo phim
-- JOIN showtime + movie + room + cinema + booking + booking_detail,
-- COUNT/SUM/MIN + GROUP BY phim + HAVING (số suất tối thiểu, doanh thu tối thiểu
-- do người dùng nhập) + WHERE (khoảng thời gian, cụm rạp) + ORDER BY doanh thu giảm dần.
-- Doanh thu chỉ tính vé của đơn đã confirmed, ghế còn hiệu lực (active/used).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_stat_showtimes_by_movie(
    p_from          TIMESTAMPTZ DEFAULT NULL,
    p_to            TIMESTAMPTZ DEFAULT NULL,
    p_cinema_id     UUID        DEFAULT NULL,
    p_min_showtimes INT         DEFAULT 1,
    p_min_revenue   NUMERIC     DEFAULT 0,
    INOUT p_refcursor REFCURSOR DEFAULT 'cur_stat_showtimes_by_movie')
LANGUAGE plpgsql AS $$
BEGIN
    -- Kiểm tra tham số
    IF p_from IS NOT NULL AND p_to IS NOT NULL AND p_from >= p_to THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Thời điểm bắt đầu thống kê (%) phải trước thời điểm kết thúc (%)!', p_from, p_to;
    END IF;
    IF p_min_showtimes IS NOT NULL AND p_min_showtimes < 1 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Số suất chiếu tối thiểu phải >= 1 (nhận được: %)!', p_min_showtimes;
    END IF;
    IF p_min_revenue IS NOT NULL AND p_min_revenue < 0 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Doanh thu tối thiểu không được âm (nhận được: %)!', p_min_revenue;
    END IF;
    IF p_cinema_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM cinema WHERE id = p_cinema_id AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Cụm rạp có id "%" không tồn tại hoặc đã bị xóa!', p_cinema_id;
    END IF;

    OPEN p_refcursor FOR
        SELECT m.id                        AS movie_id,
               m.title::TEXT               AS movie_name,
               COUNT(DISTINCT s.id)        AS total_showtimes,
               COUNT(bd.id)                AS tickets_sold,
               COALESCE(SUM(bd.price), 0)  AS revenue,
               MIN(s.start_time)           AS first_show
        FROM showtime s
        JOIN movie  m ON m.id = s.movie_id
        JOIN room   r ON r.id = s.room_id
        JOIN cinema c ON c.id = r.cinema_id
        LEFT JOIN booking b ON b.showtime_id = s.id AND b.status = 'confirmed' AND b.deleted_at IS NULL
        LEFT JOIN booking_detail bd ON bd.booking_id = b.id AND bd.status IN ('active', 'used') AND bd.deleted_at IS NULL
        WHERE s.deleted_at IS NULL AND s.status <> 'cancelled'
          AND m.deleted_at IS NULL AND r.deleted_at IS NULL AND c.deleted_at IS NULL
          AND (p_from      IS NULL OR s.start_time >= p_from)
          AND (p_to        IS NULL OR s.start_time <  p_to)
          AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
        GROUP BY m.id, m.title
        HAVING COUNT(DISTINCT s.id) >= COALESCE(p_min_showtimes, 1)
           AND COALESCE(SUM(bd.price), 0) >= COALESCE(p_min_revenue, 0)
        ORDER BY revenue DESC, movie_name ASC;
END;
$$;
