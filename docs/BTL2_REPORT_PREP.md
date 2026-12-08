# BTL2 — Chuẩn bị báo cáo & vấn đáp (đối chiếu `doc-2.md`)

> Kết quả kiểm tra ngày 08/12/2026 trên **một database PostgreSQL trống hoàn toàn**, chạy đúng thứ tự
> của `DbInitService`: `01_schema → 03_procedures → 04_triggers → 05_functions → 02_sample_data`
> (mỗi bước chạy lần lượt các module `user → cinema_room_seat → movie → showtime → booking`),
> sau đó chạy 5 file `06_*_demo_tests.sql`.
>
> **Kết quả: 30/30 file chạy không lỗi**, 5 file demo test 0 lỗi, không còn "PASS giả".
>
> ⚠️ Thứ tự chạy là bắt buộc: chạy `02_sample_data` **trước** `04_triggers` (hoặc theo thứ tự
> 01→02→03…) sẽ lỗi ở `showtime/02` (`format_id` NULL) và `booking/02` (thiếu suất chiếu),
> vì dữ liệu mẫu dựa vào trigger để tự điền `format_id`, `available_seats`, tổng tiền…

---

## 0. Đã sửa trong lần kiểm tra này

| File | Lỗi | Sửa |
|---|---|---|
| `sql/user/02_user_module_sample_data.sql` | Bảng `point_transaction` có **0 dòng** → vi phạm Mục 1.2 (≥ 5 dòng/bảng). `cgv_points`, `total_points_earned`, `tier` của `membership` bị gõ tay, không khớp với lịch sử giao dịch (hàm kiểm toán `fn_audit_user_point_history` vì thế cũng không có gì để kiểm). | Thêm 9 giao dịch `earn / redeem / expire` cho 4 thẻ. Các giá trị dẫn xuất được **trigger 2.2.2 tự tính** và cho ra đúng số cũ (120 / 850 / 2400 / 0 / 50 điểm; hạng standard / vip / vvip / standard / standard). Chạy lại nhiều lần vẫn đúng: chỉ nạp cho thẻ chưa có giao dịch nào. |
| `sql/movie/06_movie_module_demo_tests.sql` | Test 1.4a/b/c báo **PASS giả**: lỗi bắt được là `p_new_id is an output parameter but corresponding argument is not writable` (sai cú pháp gọi), không phải lỗi kiểm tra dữ liệu. | Truyền `p_new_id => v_new_id`. Giờ bắt đúng thông báo: "Tên phim … ít nhất 2 ký tự", "Thời lượng phim (5) không hợp lệ…", "Nhãn phân loại độ tuổi "R21" không hợp lệ…". |
| `sql/user/06_user_module_demo_tests.sql` | Các case lỗi (tuổi < 13, email sai, xóa bị từ chối, trigger đổi quá điểm) đều đang **bị comment**, không demo được. | Chuyển thành khối `DO … EXCEPTION` in ra `[PASS x] Bị chặn đúng: <thông báo lỗi>`. |

> Lưu ý khi chạy lại `user/02` trên DB **đang dùng**: thẻ nào chưa có giao dịch điểm nào sẽ bị đưa về
> 0 điểm rồi tính lại từ 9 giao dịch mẫu. Thẻ đã có giao dịch thật thì giữ nguyên.

---

## 1. Rủi ro còn lại — cần nhóm quyết định / chuẩn bị câu trả lời

1. **Mục 1.1 "ALL tables designed in Assignment 1"** — so với `RDBS-CGV-Main-mapping.drawio.xml`:
   - **Chưa có bảng:** `CINEMA_IMAGE`, `CORPORATE_CLIENT`, `INVOICE_RECEIVER`
     (`booking/01` chỉ gắn FK tới `invoice_receiver` *nếu bảng tồn tại*).
   - **Bị gộp lại** (lớp con → cột/enum ở lớp cha): `ADMIN/STAFF/CUSTOMER` → `users.role`;
     `STANDARD_TIER/VVIP_TIER` → `membership.tier`; `STANDARD/VIP/DELUXE/SWEETBOX_SEAT` → `seat_type`;
     `IMAX_FORMAT/STANDARD_FORMAT` → `format`; `TYPE` → `room.room_type`.
   - Nếu không bổ sung: trong báo cáo phải ghi rõ **lý do chọn cách ánh xạ lớp cha/lớp con**
     (gộp 1 bảng + cột phân loại) và vì sao 3 bảng trên chưa làm. Đây là chỗ dễ bị trừ điểm nhất.
2. **Module Showtime, Mục 2.3:** `sp_search_showtimes` và `sp_stat_showtimes_by_movie` là
   **FUNCTION** (`LANGUAGE sql`, trả về bảng), không phải `PROCEDURE`, trong khi đề ghi "stored procedures".
   Chuẩn bị câu trả lời (PostgreSQL trả tập kết quả tự nhiên nhất qua function), hoặc viết lại thành
   `PROCEDURE … INOUT p_refcursor` như 4 module còn lại.
3. **Mục 3.2 (danh sách phải gọi stored procedure):**
   - ✅ Booking (`GET /bookings` → `sp_get_user_booking_history`) và Showtime (`GET /showtimes` → `sp_search_showtimes`).
   - ❌ Màn hình Movies, Customers, Cinema trên frontend đang lấy danh sách bằng TypeORM
     (`GET /movies`, `GET /users`, `GET /cinema`), **không** qua procedure.
   - ➜ **Khi demo 3.1/3.2, dùng màn hình Booking** (đầy đủ nhất: thêm/sửa/xóa qua `sp_*_booking`,
     danh sách qua procedure có tìm kiếm/lọc/sắp xếp), dự phòng là Showtime.
4. **Mục 3.3:** màn hình Customers hiển thị `% voucher` từ `fn_calculate_user_loyalty_voucher` (function 2.4).
   Các function/report khác chỉ có API (Swagger), chưa có giao diện. Đủ điểm 3.3, nhưng nên mở thêm
   Swagger để minh họa nếu thầy hỏi.
5. Hạn nộp trên LMS (05/12 cho CC04, 06/12 cho A01) **đã qua**. Nếu chưa nộp, cần liên hệ giảng viên.

---

## 2. Bảng đối chiếu rubric theo từng module

Mỗi thành viên phụ trách 1 module, và **ai cũng phải giải thích được phần của người khác**.

### Mục 1 — Bảng & dữ liệu mẫu (27 bảng)

Số dòng sau khi nạp dữ liệu mẫu (tất cả ≥ 5):
`booking 14 · booking_combo 6 · booking_detail 21 · cinema 7 · combo 6 · fixed_amount_promo 5 ·
format 6 · free_combo_promo 5 · membership 5 · movie 6 · movie_actor 12 · movie_format 12 ·
movie_genre 12 · movie_image 8 · offline_payment 5 · online_payment 6 · payment 11 ·
percentage_promo 5 · point_transaction 9 · promotion 15 · promotion_combo 6 · promotion_condition 11 ·
room 31 · seat 3276 · seat_type 5 · showtime 10 · users 9`

### Module 1 — Users & Membership (`sql/user/`)

| Mục | Đối tượng | Nội dung chính |
|---|---|---|
| 2.1 | `sp_insert_user`, `sp_update_user`, `sp_delete_user` (bảng `users`) | Kiểm tra tên, mã trùng, email/SĐT regex, tuổi ≥ 13, role; tự cấp thẻ hội viên. **DELETE:** từ chối nếu còn đơn `pending` hoặc `confirmed` cho suất chưa chiếu, hoặc còn `cgv_points > 0`. Cho xóa thì **xóa mềm** để giữ khóa ngoại của lịch sử đơn vé. |
| 2.2.1 | `trg_check_redeem_point_balance` (BEFORE INSERT/UPDATE `point_transaction`) | Đổi/hết hạn điểm không được vượt số dư `membership.cgv_points`. Cần trigger vì phải đọc bảng khác. |
| 2.2.2 | `trg_update_membership_derived_attributes` (BEFORE INSERT `point_transaction`) | Tính `cgv_points` và `total_points_earned` trước (B), rồi từ đó suy ra `tier` (A): ≥ 1000 → vip, ≥ 3000 → vvip. Đồng thời ghi `balance_after`. |
| 2.3 | `sp_get_users_with_membership` (JOIN + WHERE + ORDER BY); `sp_report_user_spending_by_tier` (COUNT/SUM, GROUP BY, HAVING `>= p_min_total_spent`) | |
| 2.4 | `fn_calculate_user_loyalty_voucher` (cursor duyệt 10 đơn gần nhất → % voucher); `fn_audit_user_point_history` (cursor duyệt giao dịch trong năm, đối soát `balance_after`) | |

### Module 2 — Movie & Format (`sql/movie/`)

| Mục | Đối tượng | Nội dung chính |
|---|---|---|
| 2.1 | `sp_insert_movie`, `sp_update_movie`, `sp_delete_movie` (bảng `movie`) | Kiểm tra tên ≥ 2 ký tự, thời lượng 15–480 phút, nhãn tuổi (P, K, T13…), ngày, định dạng. **DELETE:** từ chối nếu còn suất `open/upcoming/full`. Chưa từng có suất chiếu thì xóa cứng, đã có lịch sử thì xóa mềm. |
| 2.2.1 | `trg_validate_movie_format`, `trg_validate_format_update`, `trg_validate_movie_update_schedule` | Phim < 60 phút không được gắn định dạng cao cấp (phụ thu ≥ 50.000đ); không gán định dạng đã ngừng; không giảm thời lượng hay đổi lịch phim mâu thuẫn với suất chiếu. |
| 2.2.2 | `trg_sync_movie_stats_from_movie_format`, `…_from_format`, `trg_sync_movie_is_now_showing` | B1 = `total_formats`, B2 = `max_format_surcharge` → A = `movie_tier` (blockbuster/featured/standard); kèm `is_now_showing`. |
| 2.3 | `sp_get_movies_with_formats`; `sp_report_movie_performance` (HAVING `>= p_min_formats`) | |
| 2.4 | `fn_estimate_movie_ticket_price_range` (cursor); `fn_evaluate_format_performance` (REFCURSOR) | |

### Module 3 — Cinema, Room & Seat (`sql/cinema_room_seat/`)

| Mục | Đối tượng | Nội dung chính |
|---|---|---|
| 2.1 | `sp_insert_cinema`, `sp_update_cinema`, `sp_delete_cinema` (bảng `cinema`) | Kiểm tra tên trùng, SĐT 8–15 chữ số, tọa độ, link Google Maps. **DELETE:** rạp phải chuyển sang ngưng hoạt động (`is_active = FALSE`) trước; chặn khi rạp còn liên kết suất chiếu; xóa cứng (`p_hard_delete`) còn bị chặn nếu ghế đã gắn với đơn vé. Mặc định xóa mềm cả rạp, phòng, ghế. |
| 2.2.1 | `trg_seat_room_compat`, `trg_room_type_change_compat`, `trg_seat_type_code_change_compat` | Phòng standard không lắp ghế deluxe; phòng 4DX không lắp sweetbox; không gắn vào rạp/phòng/loại ghế đã xóa hoặc ngừng. |
| 2.2.2 | `trg_seat_update_room_total_seats` → `trg_room_update_cinema_stats` | B = `room.total_seats` (COUNT ghế) → A1 = `cinema.total_rooms`, A2 = `cinema.total_capacity`. Có `FOR UPDATE` chống mất cập nhật. |
| 2.3 | `sp_search_cinema_rooms`; `sp_report_cinema_capacity` (HAVING `>= p_min_seats`) | |
| 2.4 | `fn_calc_room_max_revenue`; `fn_classify_cinema_tier` | |

### Module 4 — Showtime & Scheduling (`sql/showtime/`)

| Mục | Đối tượng | Nội dung chính |
|---|---|---|
| 2.1 | `sp_insert_showtime`, `sp_update_showtime`, `sp_delete_showtime` (bảng `showtime`) | Giờ chiếu trong tương lai, giá 0–1.000.000đ, ngôn ngữ/phụ đề, độ dài ≥ thời lượng phim. **DELETE:** từ chối nếu suất đã kết thúc, đã bắt đầu, hoặc còn vé hợp lệ. Cho xóa thì xóa mềm. |
| 2.2.1 | `trg_showtime_validate` | Cùng phòng không chồng lịch (cách nhau ≥ 15 phút); không chiếu trước ngày khởi chiếu; định dạng phải thuộc `movie_format`; suất đã có vé thì không đổi phim/phòng/giờ, không hủy. |
| 2.2.2 | `trg_showtime_init_seats` + trigger trên `booking_detail`/`booking` | B = `available_seats` (sức chứa − ghế đã bán) → A = `status` (`full` khi hết ghế, có ghế lại thì trở về trạng thái trước). |
| 2.3 | `sp_search_showtimes`; `sp_stat_showtimes_by_movie` ⚠️ là FUNCTION (xem rủi ro #2) | |
| 2.4 | `fn_showtime_revenue`; `fn_find_next_free_slot` | |

### Module 5 — Booking, Combo & Payment (`sql/booking/`)

| Mục | Đối tượng | Nội dung chính |
|---|---|---|
| 2.1 | `sp_insert_booking`, `sp_update_booking`, `sp_delete_booking` (bảng `booking`) | Kiểm tra suất chiếu, ghế, khuyến mãi (điều kiện, giới hạn lượt), điểm hội viên, chuyển trạng thái hợp lệ. **DELETE:** từ chối đơn `confirmed`, `refunded`, hoặc đã có payment thành công (giữ số liệu kế toán). Đơn `pending/cancelled/expired` thì xóa mềm và nhả ghế. |
| 2.2.1 | `trg_prevent_seat_double_booking`, `trg_prevent_booking_reactivation_conflict`, `trg_check_single_seat_gap_*` (CONSTRAINT TRIGGER, DEFERRABLE) | Chống đặt trùng ghế, kể cả khi khôi phục đơn; không để trống 1 ghế lẻ giữa hai ghế đã đặt. |
| 2.2.2 | `trg_sync_booking_ticket_total` / `trg_sync_booking_combo_total` → `fn_recalculate_booking_totals` | Tính B1 = `ticket_total`, B2 = `combo_total` trước, rồi suy ra A = `final_amount` (trừ giảm giá và điểm). Có `FOR UPDATE`. |
| 2.3 | `sp_get_user_booking_history`; `sp_report_showtime_revenue` (HAVING `>= p_min_revenue`) | |
| 2.4 | `fn_audit_promotion_discount_impact`; `fn_reconcile_daily_booking_payments` | |

---

## 3. Kịch bản demo trên SQL (buổi vấn đáp)

```bash
createdb btl2_demo
cd demo-sql/sql
for stage in 01 03 04 05 02; do for m in user cinema_room_seat movie showtime booking; do psql -X -q -d btl2_demo -f $m/${stage}_*.sql; done; done
```

Sau đó mở từng `0X/06_*_demo_tests.sql` và chạy **từng khối** theo đúng thứ tự mục
2.1 → 2.2.1 → 2.2.2 → 2.3 → 2.4. Mỗi khối in ra `[PASS …]` kèm **thông báo lỗi tiếng Việt cụ thể**.
Đây chính là bằng chứng cho yêu cầu "meaningful error messages".

Gợi ý cho thầy xem 2.2.2 (mỗi module 1 lệnh trước/sau):
- User: `INSERT point_transaction earn 900` vào CGV-MB-001 → `tier` đổi standard → vip.
- Cinema: thêm/xóa 1 ghế → `room.total_seats` rồi `cinema.total_capacity` đổi theo.
- Booking: thêm 1 `booking_detail` / `booking_combo` → `ticket_total`/`combo_total` rồi `final_amount` đổi theo.

## 4. Kịch bản demo ứng dụng (Phần 3)

1. Khởi động backend `demo-sql` (`npm run start:dev`) trên DB vừa tạo, rồi chạy frontend `silver-screen-cinema-suite`.
2. **3.1 + 3.2 — màn hình Bookings:** tìm theo mã/khách, lọc trạng thái, sắp xếp → tạo đơn (chọn ghế + combo)
   → sửa (áp mã KM / đổi trạng thái) → xóa đơn `pending` (thành công) → xóa đơn `confirmed`
   (bị chặn, hiện đúng thông báo của `sp_delete_booking`).
3. Cố tình gây lỗi: chọn ghế bỏ trống 1 ghế lẻ, chọn ghế người khác đang giữ → hiện thông báo từ trigger 2.2.1.
4. **3.3 — màn hình Customers:** cột `% voucher` lấy từ `fn_calculate_user_loyalty_voucher`.
   Có thể mở thêm Swagger cho `GET /bookings/showtime-revenue` (procedure 2.3 có HAVING).

## 5. Câu hỏi vấn đáp hay gặp — trả lời ngắn

- **Vì sao ràng buộc X dùng trigger mà không dùng CHECK?** CHECK chỉ thấy các cột của dòng đang ghi.
  Các ràng buộc ở 2.2.1 đều phải đọc bảng khác hoặc dòng khác (số dư điểm, lịch phòng, ghế đã đặt, loại phòng).
- **Vì sao xóa mềm?** Để giữ khóa ngoại và lịch sử (doanh thu, kế toán, đối soát). Bản ghi bị xóa
  bị loại khỏi các truy vấn bằng `deleted_at IS NULL`.
- **Thứ tự tính dẫn xuất B → A?** Trigger tính B (đếm/cộng từ bảng con) trước, rồi dùng chính giá trị
  B vừa tính để suy ra A, trong cùng một hàm và có khóa `FOR UPDATE`. Không giả định B có sẵn.
- **Vì sao kiểm tra ghế lẻ phải DEFERRABLE?** Khách chọn A1, A2, A3 trong cùng một giao dịch. Nếu kiểm tra
  ngay sau từng dòng thì A1 + A3 tạm thời bị coi là lỗi. Hoãn kiểm tra đến lúc COMMIT thì không chặn nhầm.
- **Procedure trả dữ liệu thế nào?** Qua tham số `INOUT p_refcursor` (REFCURSOR). Backend mở transaction,
  `CALL` procedure rồi `FETCH ALL` từ cursor.
