-- =============================================================================
-- BTL2 - DEMO PHẦN 2 CHO BÁO CÁO / THUYẾT TRÌNH
-- Mỗi đối tượng: 1 ví dụ ĐÚNG (chạy thành công) + 1 ví dụ VI PHẠM (bị chặn, báo lỗi cụ thể)
--
-- Chạy sau khi đã khởi tạo CSDL (01 -> 03 -> 04 -> 05 -> 02 cho cả 5 phân hệ):
--   psql -X -d <db> -f sql/07_part2_report_demo.sql
-- Toàn bộ nằm trong 1 transaction và ROLLBACK ở cuối => không làm đổi dữ liệu mẫu.
-- ON_ERROR_ROLLBACK: lệnh lỗi chỉ hoàn tác chính nó, các lệnh sau vẫn chạy tiếp.
-- =============================================================================
\set ON_ERROR_STOP off
\set ON_ERROR_ROLLBACK on
\set VERBOSITY terse
SET client_min_messages = warning;

BEGIN;

-- Dữ liệu dùng chung (lấy từ dữ liệu mẫu 02_*)
\set movie_mai      '22222222-2222-4222-8222-222222222203'
\set room_svh_imax  '33111111-1111-4111-8111-111111111101'
\set room_svh_c04   '33111111-1111-4111-8111-111111111104'
\set room_svh_c05   '33111111-1111-4111-8111-111111111105'
\set st_conan_1112  'a0000000-0000-0000-0000-000000000007'
\set st_mai_1112    'a0000000-0000-0000-0000-000000000008'

-- =============================================================================
\echo
\echo '==================== MỤC 2.1: sp_insert_showtime / sp_delete_showtime ===================='
-- =============================================================================

\echo '--- 2.1a ĐÚNG: thêm suất "Mai" lúc 10:00 ngày 20/12/2026 tại CGV Sư Vạn Hạnh - Cinema 05'
CALL sp_insert_showtime(:'movie_mai', :'room_svh_c05',
                        TIMESTAMPTZ '2026-12-20 10:00+07', NULL, 'vi', NULL, 95000, 'upcoming', NULL);

SELECT id AS new_st FROM showtime
WHERE room_id = :'room_svh_c05' AND start_time = TIMESTAMPTZ '2026-12-20 10:00+07' AND deleted_at IS NULL \gset
SELECT m.title, to_char(st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM HH24:MI') AS bat_dau,
       to_char(st.end_time   AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM HH24:MI') AS ket_thuc_tu_tinh,
       st.base_price, st.status, st.available_seats
FROM showtime st JOIN movie m ON m.id = st.movie_id
WHERE st.id = :'new_st';

\echo '--- 2.1b VI PHẠM: thêm suất có giờ chiếu trong quá khứ (01/12/2026)'
CALL sp_insert_showtime(:'movie_mai', :'room_svh_c05',
                        TIMESTAMPTZ '2026-12-01 10:00+07', NULL, 'vi', NULL, 95000, 'upcoming', NULL);

\echo '--- 2.1c ĐÚNG: xóa suất vừa thêm (chưa chiếu, chưa bán vé) => xóa mềm'
CALL sp_delete_showtime(:'new_st');
SELECT id, deleted_at IS NOT NULL AS da_xoa_mem, is_active FROM showtime WHERE id = :'new_st';

\echo '--- 2.1d VI PHẠM: xóa suất Conan 11/12 10:00 (đã bán 1 vé còn hiệu lực)'
CALL sp_delete_showtime(:'st_conan_1112');

-- =============================================================================
\echo
\echo '==================== MỤC 2.2.1: trg_showtime_validate (chống trùng lịch, đệm 15 phút) ===================='
-- =============================================================================
\echo 'Suất có sẵn trong phòng CGV Sư Vạn Hạnh - Cinema 04 ngày 11/12:'
SELECT m.title, to_char(st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS bat_dau,
       to_char(st.end_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS ket_thuc
FROM showtime st JOIN movie m ON m.id = st.movie_id
WHERE st.room_id = :'room_svh_c04' AND st.deleted_at IS NULL
  AND (st.start_time AT TIME ZONE 'Asia/Ho_Chi_Minh')::date = DATE '2026-12-11';

SELECT format_id AS fmt FROM showtime WHERE id = :'st_mai_1112' \gset

\echo '--- 2.2.1a ĐÚNG: INSERT suất bắt đầu 17:26 (= 17:11 + 15 phút dọn phòng)'
INSERT INTO showtime (movie_id, room_id, format_id, start_time, end_time, language, status, base_price)
VALUES (:'movie_mai', :'room_svh_c04', :'fmt',
        TIMESTAMPTZ '2026-12-11 17:26+07', TIMESTAMPTZ '2026-12-11 19:37+07', 'vi', 'upcoming', 90000)
RETURNING to_char(start_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS bat_dau,
          to_char(end_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS ket_thuc, status;

\echo '--- 2.2.1b VI PHẠM: INSERT suất bắt đầu 17:20 (chỉ cách suất trước 9 phút)'
INSERT INTO showtime (movie_id, room_id, format_id, start_time, end_time, language, status, base_price)
VALUES (:'movie_mai', :'room_svh_c04', :'fmt',
        TIMESTAMPTZ '2026-12-11 17:20+07', TIMESTAMPTZ '2026-12-11 19:31+07', 'vi', 'upcoming', 90000);

\echo '--- 2.2.1c VI PHẠM (thao tác UPDATE): dời suất 17:26 lên 16:00 => chồng lên suất 15:00-17:11'
UPDATE showtime SET start_time = TIMESTAMPTZ '2026-12-11 16:00+07', end_time = TIMESTAMPTZ '2026-12-11 18:11+07'
WHERE room_id = :'room_svh_c04' AND start_time = TIMESTAMPTZ '2026-12-11 17:26+07';

-- =============================================================================
\echo
\echo '==================== MỤC 2.2.2: chuỗi dẫn xuất seat -> room.total_seats (B) -> cinema.total_rooms, total_capacity (A) ===================='
-- =============================================================================
\echo 'Trước khi thay đổi:'
SELECT r.name AS phong, r.total_seats AS "B: room.total_seats", c.name AS cum_rap,
       c.total_rooms AS "A1: total_rooms", c.total_capacity AS "A2: total_capacity"
FROM room r JOIN cinema c ON c.id = r.cinema_id WHERE r.id = :'room_svh_c05';

\echo '--- 2.2.2a ĐÚNG: INSERT thêm 1 ghế K1 (ghế thường) vào Cinema 05 => B rồi A tự cập nhật'
INSERT INTO seat (room_id, seat_type_id, "row", col)
SELECT :'room_svh_c05', id, 'K', '1' FROM seat_type WHERE code = 'standard' LIMIT 1;
SELECT r.name AS phong, r.total_seats AS "B: room.total_seats", c.name AS cum_rap,
       c.total_rooms AS "A1: total_rooms", c.total_capacity AS "A2: total_capacity"
FROM room r JOIN cinema c ON c.id = r.cinema_id WHERE r.id = :'room_svh_c05';

\echo '--- 2.2.2b ĐÚNG: xóa mềm ghế K1 (UPDATE deleted_at) => B và A giảm lại'
UPDATE seat SET deleted_at = now() WHERE room_id = :'room_svh_c05' AND "row" = 'K' AND col = '1';
SELECT r.total_seats AS "B: room.total_seats", c.total_capacity AS "A2: total_capacity"
FROM room r JOIN cinema c ON c.id = r.cinema_id WHERE r.id = :'room_svh_c05';

\echo '--- 2.2.2c VI PHẠM: sửa tay cột dẫn xuất room.total_seats = 999 => trigger tính lại từ bảng seat'
UPDATE room SET total_seats = 999 WHERE id = :'room_svh_c05';
SELECT r.total_seats AS "B: room.total_seats", c.total_capacity AS "A2: total_capacity"
FROM room r JOIN cinema c ON c.id = r.cinema_id WHERE r.id = :'room_svh_c05';

-- =============================================================================
\echo
\echo '==================== MỤC 2.3: Stored Procedures truy vấn (REFCURSOR) ===================='
-- =============================================================================
\echo '--- 2.3.1a ĐÚNG: sp_search_cinema_rooms - phòng IMAX tại TP.HCM, sắp xếp theo số ghế giảm dần'
CALL sp_search_cinema_rooms('TP.HCM', NULL, 'imax', TRUE, NULL, 'total_seats', 'DESC', 'cur_rooms');
FETCH ALL FROM cur_rooms;
CLOSE cur_rooms;

\echo '--- 2.3.1b VI PHẠM: loại phòng "vip" không thuộc (standard, imax, 4dx)'
CALL sp_search_cinema_rooms('TP.HCM', NULL, 'vip', NULL, NULL, 'cinema_name', 'ASC', 'cur_rooms');

\echo '--- 2.3.2a ĐÚNG: sp_report_cinema_capacity - cụm rạp TP.HCM có >= 450 ghế (HAVING)'
CALL sp_report_cinema_capacity('TP.HCM', NULL, 450, 'cur_capacity');
FETCH ALL FROM cur_capacity;
CLOSE cur_capacity;

\echo '--- 2.3.2b VI PHẠM: ngưỡng số ghế tối thiểu âm (-1)'
CALL sp_report_cinema_capacity('TP.HCM', NULL, -1, 'cur_capacity');

-- =============================================================================
\echo
\echo '==================== MỤC 2.4: Functions dùng CURSOR + LOOP + IF ===================='
-- =============================================================================
\echo '--- 2.4.1a ĐÚNG: fn_calc_room_max_revenue - IMAX Theater (CGV Sư Vạn Hạnh), giá gốc 90.000đ'
SELECT cinema_name, room_name, room_type, total_seats, standard_seats, premium_seats,
       format_surcharge, max_revenue
FROM fn_calc_room_max_revenue(:'room_svh_imax', 90000);

\echo '--- 2.4.1b VI PHẠM: giá vé cơ bản = 0'
SELECT * FROM fn_calc_room_max_revenue(:'room_svh_imax', 0);

\echo '--- 2.4.2a ĐÚNG: fn_find_next_free_slot - IMAX Theater ngày 12/12, phim dài 166 phút'
\echo '    (phòng đã có suất 10:00-11:36 => khe 08:00 không đủ, phải dời sang sau 11:36 + 15 phút)'
SELECT to_char(fn_find_next_free_slot(:'room_svh_imax', DATE '2026-12-12', 166)
               AT TIME ZONE 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY HH24:MI') AS khe_trong_som_nhat;

\echo '--- 2.4.2b VI PHẠM: thời lượng 500 phút (ngoài khoảng 1..360)'
SELECT fn_find_next_free_slot(:'room_svh_imax', DATE '2026-12-12', 500);

ROLLBACK;
\echo
\echo '>>> Đã ROLLBACK: dữ liệu mẫu giữ nguyên.'
