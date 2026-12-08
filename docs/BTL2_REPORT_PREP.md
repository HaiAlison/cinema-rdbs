# BTL2 — Chuẩn bị báo cáo & vấn đáp (đối chiếu `doc-2.md`)

> Kết quả kiểm tra ngày 08/12/2026 trên **một database PostgreSQL trống hoàn toàn**, chạy đúng thứ tự
> của `DbInitService`: `01_schema → 03_procedures → 04_triggers → 05_functions → 02_sample_data`
> (mỗi bước chạy lần lượt các module `user → cinema_room_seat → movie → showtime → booking`),
> sau đó chạy 5 file `06_*_demo_tests.sql`.
>
> **Kết quả: 30/30 file chạy không lỗi** (cả lần chạy đầu trên DB trống lẫn lần chạy lại lần 2),
> 5 file demo test 0 lỗi, không còn "PASS giả".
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
| `sql/user/01`, `sql/user/02` | Thiếu bảng `CORPORATE_CLIENT`, `INVOICE_RECEIVER` của Mapping BTL1. | Tạo 2 bảng: PK, FK (`invoice_receiver.user_id → users`, `invoice_receiver.tax_code → corporate_client`), CHECK mã số thuế (10 số hoặc 10-3 số), email, độ dài tên/địa chỉ. Dữ liệu mẫu: 5 doanh nghiệp, 7 người nhận (5 doanh nghiệp + 2 cá nhân). `booking/01` giờ tự tạo FK `booking.invoice_receiver_id → invoice_receiver`. |
| `sql/cinema_room_seat/01`, `04` | Thiếu bảng `CINEMA_IMAGE` (thuộc tính đa trị ảnh rạp). | Tạo bảng PK `(cinema_id, image_url)`, FK → cinema, CHECK URL http(s). Trigger `trg_cinema_sync_images` đồng bộ từ cột `cinema.image_urls`, nên procedure và app không phải sửa; có sẵn 8 ảnh từ dữ liệu mẫu. |
| `sql/showtime/03`, `06`; `src/showtimes/showtimes.service.ts` | `sp_search_showtimes`, `sp_stat_showtimes_by_movie` là FUNCTION, không phải PROCEDURE. | Viết lại thành `PROCEDURE … INOUT p_refcursor` như 4 module khác, thêm kiểm tra tham số (cột/chiều sắp xếp, trạng thái, khoảng ngày, HAVING âm) và sắp xếp ngay trong procedure. Backend đổi sang `CALL` + `FETCH ALL` trong transaction. |
| `sql/booking/03`, `02`, `06`; backend `src/bookings/*`; frontend trang chi tiết vé | Chưa có chức năng xuất hoá đơn, 3 bảng `invoice_receiver`/`corporate_client` không được dùng tới. | Thêm procedure `sp_issue_booking_invoice` + API `POST /bookings/:id/invoice`, `GET /bookings/:id/invoice-receivers` + nút "Xuất hoá đơn" (xem mục 6). `sp_insert_booking` giờ chặn dùng thông tin hoá đơn của khách khác. |
| `silver-screen-cinema-suite/src/services/showtime.service.ts` | Bấm tiêu đề cột trên màn hình Showtimes **không sắp xếp được**: frontend gửi `sortBy/sortOrder`, backend chỉ đọc `sort_by/sort_dir` và bỏ qua phần còn lại. | Đổi tên tham số trước khi gọi API. |

> Lưu ý khi chạy lại `user/02` trên DB **đang dùng**: thẻ nào chưa có giao dịch điểm nào sẽ bị đưa về
> 0 điểm rồi tính lại từ 9 giao dịch mẫu. Thẻ đã có giao dịch thật thì giữ nguyên.

---

## 1. Rủi ro còn lại & nội dung cần đưa vào báo cáo

1. **Mục 1.1: 11 bảng lớp con của Mapping BTL1 được gộp vào bảng cha** (nhóm đã chọn không tách).
   Cần đưa đoạn giải thích dưới đây vào báo cáo (đọc kỹ để trả lời vấn đáp):

   | Lớp con trong Mapping BTL1 | Cài đặt ở BTL2 |
   |---|---|
   | `CUSTOMER`, `STAFF`, `ADMIN` | 1 bảng `users` + cột phân loại `role` (enum `customer/staff/admin`) |
   | `STANDARD_TIER`, `VVIP_TIER` | 1 bảng `membership` + cột `tier` (enum `standard/vip/vvip`) |
   | `STANDARD_SEAT`, `VIP_SEAT`, `SWEETBOX_SEAT`, `DELUXE_SEAT` | 1 bảng `seat_type` + cột `code` (enum) |
   | `STANDARD_FORMAT`, `IMAX_FORMAT`, `4DX_FORMAT` | 1 bảng `room` + cột `room_type` (enum `standard/imax/4dx`) |

   > **Lý do:** Theo các phương án ánh xạ chuyên biệt hóa (EERD → quan hệ), nhóm chọn phương án
   > *"một bảng cho cả lớp cha và lớp con, có thuộc tính phân loại"* thay cho *"mỗi lớp con một bảng"*, vì:
   > (1) các chuyên biệt hóa này **rời nhau (disjoint) và toàn phần**: mỗi bản ghi thuộc đúng một lớp con, nên
   > một cột enum + `NOT NULL` diễn đạt đúng ràng buộc mà không cần trigger kiểm tra chéo bảng;
   > (2) **lớp con thay đổi theo thời gian**: `membership.tier` là thuộc tính dẫn xuất do trigger 2.2.2 tự
   > nâng hạng; nếu tách bảng thì mỗi lần lên hạng phải xóa dòng ở bảng con này và thêm vào bảng con khác.
   > Phòng chiếu đổi loại và loại ghế cũng tương tự;
   > (3) các trigger nghiệp vụ (phòng standard không lắp ghế deluxe, phòng 4DX không lắp sweetbox, giá theo
   > hạng thẻ…) chỉ cần đọc một cột, không phải JOIN 3–4 bảng con.
   > **Đánh đổi:** các thuộc tính riêng của lớp con trong thiết kế (`armrest_type`, `recline_angle`,
   > `concierge`, `lounge_access`, `screen_size`…) chưa được lưu. Nếu cần thì thêm thành cột cho phép NULL
   > ở bảng cha, kèm CHECK theo cột phân loại.

2. **Màn hình demo Phần 3:** dùng **Showtimes** cho 3.1 + 3.2 và **Customers** cho 3.3 (chi tiết ở mục 4).
   Màn hình Movies, Customers, Cinema lấy danh sách bằng TypeORM, không qua procedure: **không demo 3.2 bằng các màn hình này**.
   Màn hình Bookings của admin chỉ xem được (không sửa/xóa từ danh sách, không chọn được cột sắp xếp),
   nên cũng không phù hợp cho 3.2.
3. Hạn nộp trên LMS (05/12 cho CC04, 06/12 cho A01) **đã qua**. Nếu chưa nộp, cần liên hệ giảng viên.

---

## 2. Bảng đối chiếu rubric theo từng module

Mỗi thành viên phụ trách 1 module, và **ai cũng phải giải thích được phần của người khác**.

### Mục 1 — Bảng & dữ liệu mẫu (30 bảng)

Số dòng sau khi nạp dữ liệu mẫu (tất cả ≥ 5):
`booking 14 · booking_combo 6 · booking_detail 21 · cinema 7 · cinema_image 8 · combo 6 ·
corporate_client 5 · fixed_amount_promo 5 · invoice_receiver 7 ·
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
| 2.3 | `sp_search_showtimes` (JOIN 5 bảng, WHERE theo từ khóa/rạp/phòng/khoảng ngày/trạng thái/giá, ORDER BY theo cột người dùng chọn); `sp_stat_showtimes_by_movie` (COUNT/SUM/MIN, GROUP BY phim, HAVING số suất & doanh thu tối thiểu) | Cả hai là PROCEDURE `INOUT p_refcursor`, có kiểm tra tham số |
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
2. **3.1 + 3.2 — màn hình Showtimes** (bảng `showtime` là bảng của mục 2.1 module Showtime):
   - Danh sách lấy từ `GET /showtimes` → `CALL sp_search_showtimes(...)` (procedure 2.3) với tham số người
     dùng nhập: ô tìm kiếm (tên phim/rạp/phòng/định dạng, không cần dấu), lọc trạng thái, bấm tiêu đề cột để sắp xếp.
   - Thêm → `sp_insert_showtime`; Sửa (chọn dòng) → `sp_update_showtime`; Xóa (chọn dòng) → `sp_delete_showtime`.
   - Cố tình gây lỗi để hiện thông báo cụ thể: đặt suất trùng giờ với suất khác cùng phòng (trigger 2.2.1),
     giá vé 0đ, giờ kết thúc ngắn hơn thời lượng phim, xóa suất đã có vé.
3. **3.3 — màn hình Customers:** cột `% voucher` lấy từ `fn_calculate_user_loyalty_voucher` (function 2.4).
   Có thể mở thêm Swagger cho `GET /showtimes/stat-by-movie` (procedure 2.3 có HAVING) và
   `GET /showtimes/function/free-slot` (function 2.4).
4. Nếu còn thời gian: đặt vé bên giao diện khách để minh họa trigger chống trùng ghế, chống để trống 1 ghế lẻ,
   và trigger tính `final_amount`.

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

---

## 6. Chức năng xuất hoá đơn (`sp_issue_booking_invoice`)

**Mục đích:** gắn thông tin xuất hoá đơn (`INVOICE_RECEIVER`, kèm `CORPORATE_CLIENT` nếu là doanh nghiệp)
vào `BOOKING.invoice_receiver_id`. Đây là nơi 3 bảng mới bổ sung ở Mục 1.1 được dùng thật trong nghiệp vụ.

**Hai cách gọi (chọn đúng một):**
- `p_receiver_id`: dùng lại thông tin khách đã lưu.
- `p_billing_address`, `p_billing_email` (+ `p_tax_code`, `p_company_name`, `p_representative`): nhập mới.
  Mã số thuế chưa có thì procedure tự tạo `CORPORATE_CLIENT`; thông tin trùng hệt bản đã lưu thì dùng lại.

**Không cho xuất khi** (mỗi trường hợp có thông báo lỗi riêng):
| Điều kiện | Lý do |
|---|---|
| Đơn không tồn tại / đã xoá | — |
| Trạng thái khác `confirmed` (pending, cancelled, expired, refunded) | Chưa phát sinh doanh thu, hoặc doanh thu đã bị huỷ/hoàn |
| Tổng tiền 0đ | Trả hết bằng điểm/khuyến mãi, không có gì để xuất |
| Đơn đã có hoá đơn | Mỗi đơn chỉ một hoá đơn, tránh kê khai doanh thu hai lần |
| Thông tin đã lưu thuộc khách khác | Không xuất hoá đơn đơn của người này cho người khác |
| MST sai định dạng / MST mới thiếu tên công ty hoặc người đại diện / email, địa chỉ sai | Kiểm tra dữ liệu nhập |
| Vừa chọn thông tin đã lưu vừa nhập thông tin mới | Không rõ ý người dùng |

Procedure khoá dòng booking bằng `FOR UPDATE`, nên hai yêu cầu xuất hoá đơn gửi cùng lúc không thể cùng thành công.

**Demo SQL:** `sql/booking/06_booking_module_demo_tests.sql`, mục 5 (5.1 thành công, 5.2–5.9 các trường hợp bị chặn).
Dữ liệu mẫu: đơn `BK2026000003` đã xuất hoá đơn sẵn (dùng để demo "đã xuất rồi"); đơn
`BK2026000006` (khách USR001, đã thanh toán) để trống, dùng để demo xuất trực tiếp.

**Demo trên app:** mở trang chi tiết vé của đơn `BK2026000006` (từ màn hình Bookings → Details →
"Open ticket page"). Trong ô **Hoá đơn** bấm **Xuất hoá đơn**, sau đó:
1. Tab "Thông tin đã lưu": chọn Công ty Sao Mai hoặc hoá đơn cá nhân.
2. Hoặc tab "Nhập thông tin mới", tick "Xuất hoá đơn cho doanh nghiệp", nhập MST mới
   mà không nhập tên công ty. Dialog sẽ hiện đúng thông báo lỗi của procedure.
3. Nhập đủ tên công ty và người đại diện rồi xuất. Ô Hoá đơn chuyển sang "Đã xuất hoá đơn";
   màn hình Bookings (admin) cũng hiện thông tin hoá đơn.

