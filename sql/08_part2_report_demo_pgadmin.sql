-- =============================================================================
-- BTL2 - DEMO PHẦN 2 (BẢN DÙNG CHO pgAdmin 4)
-- Cùng nội dung với 07_part2_report_demo.sql (bản psql): mỗi đối tượng có
-- 1 ví dụ ĐÚNG và 1 ví dụ VI PHẠM. File này chỉ dùng SQL thuần, không có lệnh \set, \echo.
--
-- CÁCH DÙNG TRONG pgAdmin (Query Tool, kết nối tới CSDL đã nạp đủ 01 -> 05 -> 02):
--   * Chạy CẢ FILE (F5): mọi kết quả in ở tab "Messages" (dạng NOTICE).
--   * Chạy TỪNG VÍ DỤ: bôi đen một khối DO $$ ... $$; rồi bấm F5.
--   * PHẦN B ở cuối file: bôi đen từng câu để xem kết quả dạng bảng ở tab "Data Output".
--
-- AN TOÀN: mọi ví dụ ĐÚNG có thay đổi dữ liệu đều tự hoàn tác (RAISE 'ROLLBACK_DEMO'
-- bên trong khối con), còn ví dụ VI PHẠM thì bị chặn nên không ghi gì. Chạy lại
-- bao nhiêu lần cũng không làm đổi dữ liệu mẫu.
--
-- Dữ liệu mẫu dùng trong demo (từ các file 02_*):
--   Phim "Mai"                     22222222-2222-4222-8222-222222222203 (131 phút)
--   CGV Sư Vạn Hạnh - IMAX Theater 33111111-1111-4111-8111-111111111101
--   CGV Sư Vạn Hạnh - Cinema 04    33111111-1111-4111-8111-111111111104 (có suất Mai 15:00-17:11 ngày 11/12/2026)
--   CGV Sư Vạn Hạnh - Cinema 05    33111111-1111-4111-8111-111111111105
--   Suất Conan 11/12/2026 10:00    a0000000-0000-0000-0000-000000000007 (đã bán 1 vé)
--   Suất Mai   11/12/2026 15:00    a0000000-0000-0000-0000-000000000008
-- =============================================================================

SET client_min_messages = notice;

-- #############################################################################
-- PHẦN A. CHẠY CẢ FILE HOẶC TỪNG KHỐI — KẾT QUẢ Ở TAB "Messages"
-- #############################################################################

-- =============================================================================
-- MỤC 2.1 — sp_insert_showtime / sp_delete_showtime
-- =============================================================================

-- 2.1a + 2.1c ĐÚNG: thêm suất "Mai" 20/12/2026 10:00 tại Cinema 05, rồi xóa suất vừa thêm
DO $$
DECLARE
    v_id UUID;
    r    RECORD;
BEGIN
    RAISE NOTICE '==================== MỤC 2.1 ====================';
    BEGIN
        RAISE NOTICE '--- 2.1a ĐÚNG: thêm suất "Mai" lúc 10:00 ngày 20/12/2026 tại CGV Sư Vạn Hạnh - Cinema 05';
        CALL sp_insert_showtime('22222222-2222-4222-8222-222222222203', '33111111-1111-4111-8111-111111111105',
                                TIMESTAMPTZ '2026-12-20 10:00+07', NULL, 'vi', NULL, 95000, 'upcoming', v_id);
        SELECT m.title,
               to_char(st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM HH24:MI') AS bat_dau,
               to_char(st.end_time   AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM HH24:MI') AS ket_thuc,
               st.base_price, st.status, st.available_seats
        INTO r
        FROM showtime st JOIN movie m ON m.id = st.movie_id
        WHERE st.id = v_id;
        RAISE NOTICE '>>> Đã thêm suất id=%: phim "%", bắt đầu %, kết thúc TỰ TÍNH %, giá %, trạng thái %, ghế trống %',
            v_id, r.title, r.bat_dau, r.ket_thuc, r.base_price, r.status, r.available_seats;

        RAISE NOTICE '--- 2.1c ĐÚNG: xóa suất vừa thêm (chưa chiếu, chưa bán vé) => xóa mềm';
        CALL sp_delete_showtime(v_id);
        SELECT deleted_at IS NOT NULL AS da_xoa_mem, is_active INTO r FROM showtime WHERE id = v_id;
        RAISE NOTICE '>>> Sau khi xóa: da_xoa_mem = %, is_active = %', r.da_xoa_mem, r.is_active;

        RAISE EXCEPTION 'ROLLBACK_DEMO';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'ROLLBACK_DEMO' THEN RAISE; END IF;
        RAISE NOTICE '(Đã hoàn tác thay đổi của 2.1a/2.1c)';
    END;
END $$;

-- 2.1b VI PHẠM: thêm suất có giờ chiếu trong quá khứ
DO $$
DECLARE v_id UUID;
BEGIN
    RAISE NOTICE '--- 2.1b VI PHẠM: thêm suất có giờ chiếu trong quá khứ (01/12/2026)';
    BEGIN
        CALL sp_insert_showtime('22222222-2222-4222-8222-222222222203', '33111111-1111-4111-8111-111111111105',
                                TIMESTAMPTZ '2026-12-01 10:00+07', NULL, 'vi', NULL, 95000, 'upcoming', v_id);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.1b: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- 2.1d VI PHẠM: xóa suất Conan 11/12 10:00 đã bán 1 vé còn hiệu lực
DO $$
BEGIN
    RAISE NOTICE '--- 2.1d VI PHẠM: xóa suất Conan 11/12/2026 10:00 (đã bán 1 vé còn hiệu lực)';
    BEGIN
        CALL sp_delete_showtime('a0000000-0000-0000-0000-000000000007');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.1d: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- =============================================================================
-- MỤC 2.2.1 — trg_showtime_validate (chống trùng lịch phòng, đệm 15 phút)
-- Phòng Cinema 04 đã có suất "Mai" 15:00-17:11 ngày 11/12/2026.
-- =============================================================================

-- 2.2.1a ĐÚNG (INSERT lúc 17:26) + 2.2.1c VI PHẠM (UPDATE dời suất đó lên 16:00)
DO $$
DECLARE
    v_new UUID;
    r     RECORD;
BEGIN
    RAISE NOTICE '==================== MỤC 2.2.1 ====================';
    BEGIN
        RAISE NOTICE '--- 2.2.1a ĐÚNG: INSERT suất bắt đầu 17:26 (= 17:11 + 15 phút dọn phòng)';
        INSERT INTO showtime (movie_id, room_id, format_id, start_time, end_time, language, status, base_price)
        VALUES ('22222222-2222-4222-8222-222222222203', '33111111-1111-4111-8111-111111111104',
                (SELECT format_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000008'),
                TIMESTAMPTZ '2026-12-11 17:26+07', TIMESTAMPTZ '2026-12-11 19:37+07', 'vi', 'upcoming', 90000)
        RETURNING id INTO v_new;
        SELECT to_char(start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS bd,
               to_char(end_time   AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS kt, status
        INTO r FROM showtime WHERE id = v_new;
        RAISE NOTICE '>>> Thêm thành công suất %-% (trạng thái %)', r.bd, r.kt, r.status;

        RAISE NOTICE '--- 2.2.1c VI PHẠM (thao tác UPDATE): dời suất 17:26 lên 16:00 => chồng lên suất 15:00-17:11';
        BEGIN
            UPDATE showtime
            SET start_time = TIMESTAMPTZ '2026-12-11 16:00+07', end_time = TIMESTAMPTZ '2026-12-11 18:11+07'
            WHERE id = v_new;
            RAISE EXCEPTION 'LỖI DEMO 2.2.1c: lệnh vi phạm KHÔNG bị chặn!';
        EXCEPTION WHEN OTHERS THEN
            IF SQLERRM LIKE 'LỖI DEMO%' THEN RAISE; END IF;
            RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        END;

        RAISE EXCEPTION 'ROLLBACK_DEMO';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'ROLLBACK_DEMO' THEN RAISE; END IF;
        RAISE NOTICE '(Đã hoàn tác thay đổi của 2.2.1a)';
    END;
END $$;

-- 2.2.1b VI PHẠM: INSERT suất bắt đầu 17:20 (chỉ cách suất trước 9 phút)
DO $$
BEGIN
    RAISE NOTICE '--- 2.2.1b VI PHẠM: INSERT suất bắt đầu 17:20 (chỉ cách suất 15:00-17:11 có 9 phút)';
    BEGIN
        INSERT INTO showtime (movie_id, room_id, format_id, start_time, end_time, language, status, base_price)
        VALUES ('22222222-2222-4222-8222-222222222203', '33111111-1111-4111-8111-111111111104',
                (SELECT format_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000008'),
                TIMESTAMPTZ '2026-12-11 17:20+07', TIMESTAMPTZ '2026-12-11 19:31+07', 'vi', 'upcoming', 90000);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.2.1b: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- =============================================================================
-- MỤC 2.2.2 — Chuỗi dẫn xuất seat -> room.total_seats (B) -> cinema.total_rooms, total_capacity (A)
-- =============================================================================
DO $$
DECLARE
    c_room CONSTANT UUID := '33111111-1111-4111-8111-111111111105';   -- Cinema 05
    r RECORD;
BEGIN
    RAISE NOTICE '==================== MỤC 2.2.2 ====================';
    BEGIN
        SELECT r2.total_seats AS b, c.total_rooms AS a1, c.total_capacity AS a2 INTO r
        FROM room r2 JOIN cinema c ON c.id = r2.cinema_id WHERE r2.id = c_room;
        RAISE NOTICE 'Trước khi thay đổi: B room.total_seats = %, A1 cinema.total_rooms = %, A2 cinema.total_capacity = %', r.b, r.a1, r.a2;

        RAISE NOTICE '--- 2.2.2a ĐÚNG: INSERT thêm ghế K1 (ghế thường) vào Cinema 05';
        INSERT INTO seat (room_id, seat_type_id, "row", col)
        SELECT c_room, id, 'K', '1' FROM seat_type WHERE code = 'standard' AND deleted_at IS NULL LIMIT 1;
        SELECT r2.total_seats AS b, c.total_rooms AS a1, c.total_capacity AS a2 INTO r
        FROM room r2 JOIN cinema c ON c.id = r2.cinema_id WHERE r2.id = c_room;
        RAISE NOTICE '>>> Sau INSERT: B = %, A1 = %, A2 = %', r.b, r.a1, r.a2;

        RAISE NOTICE '--- 2.2.2b ĐÚNG: xóa mềm ghế K1 (UPDATE deleted_at)';
        UPDATE seat SET deleted_at = now() WHERE room_id = c_room AND "row" = 'K' AND col = '1';
        SELECT r2.total_seats AS b, c.total_capacity AS a2 INTO r
        FROM room r2 JOIN cinema c ON c.id = r2.cinema_id WHERE r2.id = c_room;
        RAISE NOTICE '>>> Sau xóa mềm: B = %, A2 = %', r.b, r.a2;

        RAISE NOTICE '--- 2.2.2c VI PHẠM: sửa tay cột dẫn xuất room.total_seats = 999';
        UPDATE room SET total_seats = 999 WHERE id = c_room;
        SELECT r2.total_seats AS b, c.total_capacity AS a2 INTO r
        FROM room r2 JOIN cinema c ON c.id = r2.cinema_id WHERE r2.id = c_room;
        RAISE NOTICE '>>> Trigger bỏ qua giá trị nhập tay, tính lại từ bảng seat: B = %, A2 = %', r.b, r.a2;

        RAISE EXCEPTION 'ROLLBACK_DEMO';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'ROLLBACK_DEMO' THEN RAISE; END IF;
        RAISE NOTICE '(Đã hoàn tác thay đổi của 2.2.2)';
    END;
END $$;

-- =============================================================================
-- MỤC 2.3 — Stored Procedures truy vấn (INOUT REFCURSOR)
-- =============================================================================

-- 2.3.1a ĐÚNG: sp_search_cinema_rooms - phòng IMAX tại TP.HCM, sắp xếp theo số ghế giảm dần
DO $$
DECLARE
    v_cur REFCURSOR := 'cur_rooms_demo';
    r     RECORD;
    n     INT := 0;
BEGIN
    RAISE NOTICE '==================== MỤC 2.3 ====================';
    RAISE NOTICE '--- 2.3.1a ĐÚNG: sp_search_cinema_rooms - phòng IMAX tại TP.HCM, sắp xếp theo số ghế giảm dần';
    CALL sp_search_cinema_rooms('TP.HCM', NULL, 'imax', TRUE, NULL, 'total_seats', 'DESC', v_cur);
    LOOP
        FETCH v_cur INTO r;
        EXIT WHEN NOT FOUND;
        n := n + 1;
        RAISE NOTICE '    % | % | % | % | % ghế', r.cinema_name, r.ward, r.room_name, r.room_type, r.total_seats;
    END LOOP;
    CLOSE v_cur;
    RAISE NOTICE '>>> % dòng', n;
END $$;

-- 2.3.1b VI PHẠM: loại phòng "vip" không thuộc (standard, imax, 4dx)
DO $$
DECLARE v_cur REFCURSOR := 'cur_rooms_bad';
BEGIN
    RAISE NOTICE '--- 2.3.1b VI PHẠM: sp_search_cinema_rooms với loại phòng "vip"';
    BEGIN
        CALL sp_search_cinema_rooms('TP.HCM', NULL, 'vip', NULL, NULL, 'cinema_name', 'ASC', v_cur);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.3.1b: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- 2.3.2a ĐÚNG: sp_report_cinema_capacity - cụm rạp TP.HCM có >= 450 ghế (HAVING)
DO $$
DECLARE
    v_cur REFCURSOR := 'cur_capacity_demo';
    r     RECORD;
    n     INT := 0;
BEGIN
    RAISE NOTICE '--- 2.3.2a ĐÚNG: sp_report_cinema_capacity - cụm rạp TP.HCM có >= 450 ghế';
    CALL sp_report_cinema_capacity('TP.HCM', NULL, 450, v_cur);
    LOOP
        FETCH v_cur INTO r;
        EXIT WHEN NOT FOUND;
        n := n + 1;
        RAISE NOTICE '    % | % phòng | % ghế | phụ thu TB % | phụ thu max %',
            r.cinema_name, r.active_room_count, r.total_seat_count, r.avg_surcharge, r.max_surcharge;
    END LOOP;
    CLOSE v_cur;
    RAISE NOTICE '>>> % dòng', n;
END $$;

-- 2.3.2b VI PHẠM: ngưỡng số ghế tối thiểu âm
DO $$
DECLARE v_cur REFCURSOR := 'cur_capacity_bad';
BEGIN
    RAISE NOTICE '--- 2.3.2b VI PHẠM: sp_report_cinema_capacity với ngưỡng số ghế = -1';
    BEGIN
        CALL sp_report_cinema_capacity('TP.HCM', NULL, -1, v_cur);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.3.2b: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- =============================================================================
-- MỤC 2.4 — Functions dùng CURSOR + LOOP + IF
-- =============================================================================

-- 2.4.1a ĐÚNG + 2.4.1b VI PHẠM: fn_calc_room_max_revenue
DO $$
DECLARE r RECORD;
BEGIN
    RAISE NOTICE '==================== MỤC 2.4 ====================';
    RAISE NOTICE '--- 2.4.1a ĐÚNG: fn_calc_room_max_revenue - IMAX Theater (CGV Sư Vạn Hạnh), giá gốc 90.000đ';
    SELECT * INTO r FROM fn_calc_room_max_revenue('33111111-1111-4111-8111-111111111101', 90000);
    RAISE NOTICE '>>> %', r.revenue_summary;

    RAISE NOTICE '--- 2.4.1b VI PHẠM: giá vé cơ bản = 0';
    BEGIN
        PERFORM * FROM fn_calc_room_max_revenue('33111111-1111-4111-8111-111111111101', 0);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.4.1b: lệnh vi phạm KHÔNG bị chặn!';
END $$;

-- 2.4.2a ĐÚNG + 2.4.2b VI PHẠM: fn_find_next_free_slot
DO $$
DECLARE v_slot TIMESTAMPTZ;
BEGIN
    RAISE NOTICE '--- 2.4.2a ĐÚNG: fn_find_next_free_slot - IMAX Theater ngày 12/12/2026, phim dài 166 phút';
    RAISE NOTICE '    (phòng đã có suất 10:00-11:36 => khe 08:00 không đủ, phải dời sang 11:36 + 15 phút)';
    v_slot := fn_find_next_free_slot('33111111-1111-4111-8111-111111111101', DATE '2026-12-12', 166);
    RAISE NOTICE '>>> Khe trống sớm nhất: %', to_char(v_slot AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI');

    RAISE NOTICE '--- 2.4.2b VI PHẠM: thời lượng 500 phút (ngoài khoảng 1..360)';
    BEGIN
        v_slot := fn_find_next_free_slot('33111111-1111-4111-8111-111111111101', DATE '2026-12-12', 500);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> BỊ CHẶN ĐÚNG: %', SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION 'LỖI DEMO 2.4.2b: lệnh vi phạm KHÔNG bị chặn!';
END $$;


-- #############################################################################
-- PHẦN B. XEM KẾT QUẢ DẠNG BẢNG (tab "Data Output")
-- Bôi đen TỪNG CÂU (hoặc cặp CALL + FETCH) rồi bấm F5. Các câu đều chỉ đọc dữ liệu.
-- Câu VI PHẠM khi chạy riêng sẽ hiện lỗi đỏ đúng như thông báo của thủ tục/hàm.
-- #############################################################################

-- [B1] 2.3.1a ĐÚNG — bôi đen CẢ 2 DÒNG (CALL + FETCH) rồi F5
CALL sp_search_cinema_rooms('TP.HCM', NULL, 'imax', TRUE, NULL, 'total_seats', 'DESC', 'cur_rooms');
FETCH ALL FROM cur_rooms;

-- [B2] 2.3.2a ĐÚNG — bôi đen CẢ 2 DÒNG (CALL + FETCH) rồi F5
CALL sp_report_cinema_capacity('TP.HCM', NULL, 450, 'cur_capacity');
FETCH ALL FROM cur_capacity;

-- [B3] 2.4.1a ĐÚNG
SELECT cinema_name, room_name, room_type, total_seats, standard_seats, premium_seats,
       format_surcharge, max_revenue
FROM fn_calc_room_max_revenue('33111111-1111-4111-8111-111111111101', 90000);

-- [B4] 2.4.2a ĐÚNG
SELECT to_char(fn_find_next_free_slot('33111111-1111-4111-8111-111111111101', DATE '2026-12-12', 166)
               AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI') AS khe_trong_som_nhat;

-- [B5] Lịch phòng Cinema 04 ngày 11/12/2026 (bối cảnh cho Mục 2.2.1)
SELECT m.title,
       to_char(st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS bat_dau,
       to_char(st.end_time   AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS ket_thuc
FROM showtime st JOIN movie m ON m.id = st.movie_id
WHERE st.room_id = '33111111-1111-4111-8111-111111111104' AND st.deleted_at IS NULL
  AND (st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh')::date = DATE '2026-12-11';

-- [B6] Giá trị dẫn xuất hiện tại của Cinema 05 và cụm rạp (bối cảnh cho Mục 2.2.2)
SELECT r.name AS phong, r.total_seats AS "B: room.total_seats", c.name AS cum_rap,
       c.total_rooms AS "A1: total_rooms", c.total_capacity AS "A2: total_capacity"
FROM room r JOIN cinema c ON c.id = r.cinema_id
WHERE r.id = '33111111-1111-4111-8111-111111111105';

-- [B7] Các câu VI PHẠM chạy riêng (mỗi câu sẽ báo lỗi đỏ, không ghi gì vào CSDL)
-- CALL sp_insert_showtime('22222222-2222-4222-8222-222222222203', '33111111-1111-4111-8111-111111111105', TIMESTAMPTZ '2026-12-01 10:00+07', NULL, 'vi', NULL, 95000, 'upcoming', NULL);
-- CALL sp_delete_showtime('a0000000-0000-0000-0000-000000000007');
-- CALL sp_search_cinema_rooms('TP.HCM', NULL, 'vip', NULL, NULL, 'cinema_name', 'ASC', 'cur_rooms');
-- CALL sp_report_cinema_capacity('TP.HCM', NULL, -1, 'cur_capacity');
-- SELECT * FROM fn_calc_room_max_revenue('33111111-1111-4111-8111-111111111101', 0);
-- SELECT fn_find_next_free_slot('33111111-1111-4111-8111-111111111101', DATE '2026-12-12', 500);
-- (Bỏ dấu "-- " ở đầu một dòng, bôi đen dòng đó rồi F5)
