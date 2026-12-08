# BTL2 — Chuẩn bị báo cáo & vấn đáp (đối chiếu `doc-2.md`)

> **Trạng thái ngày 08/12/2026:** mọi chỗ sửa đã được commit
> (`demo-sql` @ `39c2d68`, `silver-screen-cinema-suite` @ `41d05dc`).
>
> Kiểm tra lại trên **một database PostgreSQL trống hoàn toàn**, từ đúng bản đã commit:
> - Nạp theo thứ tự của `DbInitService`: `01_schema → 03_procedures → 04_triggers → 05_functions → 02_sample_data`,
>   mỗi bước chạy các module `user → cinema_room_seat → movie → showtime → booking`.
>   **30/30 file, 0 lỗi**, chạy lại lần 2 trên cùng DB vẫn 0 lỗi (script chạy lại được).
> - 5 file `06_*_demo_tests.sql`: **0 lỗi, 0 FAIL**, không còn "PASS giả".
> - Database có đúng **30 bảng**, bảng nào cũng ≥ 5 dòng.

---

## 0. Những gì đã sửa so với bản trước

| Vấn đề (theo rubric) | Đã sửa | File |
|---|---|---|
| **1.1** Thiếu 3 bảng độc lập của Mapping BTL1 | Thêm `CINEMA_IMAGE`, `CORPORATE_CLIENT`, `INVOICE_RECEIVER` với đủ PK, FK, CHECK; mỗi bảng ≥ 5 dòng mẫu. `booking.invoice_receiver_id` giờ có FK. Ảnh rạp được trigger `trg_cinema_sync_images` đồng bộ từ `cinema.image_urls`, nên procedure và app không phải sửa. | `user/01,02,06`, `cinema_room_seat/01,04,06`, `booking/01` |
| **1.2** `point_transaction` có 0 dòng; điểm/hạng thẻ gõ tay, không khớp lịch sử | 9 giao dịch `earn/redeem/expire`; `cgv_points`, `total_points_earned`, `tier` do **trigger 2.2.2 tự tính**, ra đúng số cũ (120 / 850 / 2400 / 0 / 50 điểm). | `user/02` |
| **2.3** Module Showtime dùng FUNCTION | `sp_search_showtimes`, `sp_stat_showtimes_by_movie` thành `PROCEDURE … INOUT p_refcursor` như 4 module còn lại; có kiểm tra tham số và sắp xếp theo cột người dùng chọn (whitelist). Backend gọi `CALL` + `FETCH ALL` trong transaction. | `showtime/03,06`, `src/showtimes/showtimes.service.ts` |
| Demo test báo **PASS giả** | Lời gọi truyền hằng vào tham số `INOUT` báo lỗi `… is not writable`, và lỗi này bị bắt nhầm thành PASS. Nay truyền biến, nên bắt đúng thông báo nghiệp vụ. | `movie/06`, `showtime/06`, `user/06` |
| Module Movie chưa có test DELETE bị từ chối vì còn suất chiếu | Thêm test **1.4e**: xoá phim *Dune* (còn 3 suất đang bán) → bị chặn. | `movie/06` |
| Case lỗi của module User bị comment | Chuyển thành khối `DO … EXCEPTION` in `[PASS x] Bị chặn đúng: <thông báo>`. | `user/06` |
| **3.2** Màn hình Showtimes không sắp xếp được | Frontend gửi `sortBy/sortOrder`, trong khi backend đọc `sort_by/sort_dir`; đã đổi tên tham số. Thêm ô lọc trạng thái. | `src/services/showtime.service.ts`, `management-configs.ts` |
| 3 bảng mới chưa được dùng trong nghiệp vụ | Thêm chức năng **xuất hoá đơn** `sp_issue_booking_invoice` + API + giao diện (mục 6). `sp_insert_booking` chặn dùng thông tin hoá đơn của khách khác. | `booking/02,03,06`, `src/bookings/*`, frontend `booking-invoice.tsx` |

> ⚠️ **DB thật của nhóm** (đã tạo từ trước) cần chạy lại các file đã đổi theo đúng thứ tự giai đoạn, hoặc
> xoá DB tạo lại từ đầu (khuyên dùng trước buổi vấn đáp). Khi chạy lại `user/02`: thẻ nào **chưa có** giao dịch
> điểm sẽ bị đưa về 0 rồi tính lại từ giao dịch mẫu; thẻ đã có giao dịch thì giữ nguyên.

---

## 1. Nội dung bắt buộc phải có trong báo cáo

### 1.1 Giải thích việc gộp 11 bảng lớp con (dễ bị trừ điểm nhất)

| Lớp con trong Mapping BTL1 | Cài đặt ở BTL2 |
|---|---|
| `CUSTOMER`, `STAFF`, `ADMIN` | 1 bảng `users` + cột phân loại `role` (enum `customer/staff/admin`) |
| `STANDARD_TIER`, `VVIP_TIER` | 1 bảng `membership` + cột `tier` (enum `standard/vip/vvip`) |
| `STANDARD_SEAT`, `VIP_SEAT`, `SWEETBOX_SEAT`, `DELUXE_SEAT` | 1 bảng `seat_type` + cột `code` (enum) |
| `STANDARD_FORMAT`, `IMAX_FORMAT`, `4DX_FORMAT` | 1 bảng `room` + cột `room_type` (enum `standard/imax/4dx`) |

Đoạn văn đưa vào báo cáo:

> Với các chuyên biệt hoá trên, nhóm chọn phương án ánh xạ *"một bảng chung cho lớp cha và các lớp con,
> có thuộc tính phân loại"* thay cho *"mỗi lớp con một bảng"*, vì:
> 1. Các chuyên biệt hoá này **rời nhau (disjoint) và toàn phần**: mỗi bản ghi thuộc đúng một lớp con.
>    Một cột enum `NOT NULL` diễn đạt đúng ràng buộc đó mà không cần trigger kiểm tra chéo bảng.
> 2. **Lớp con thay đổi theo thời gian.** `membership.tier` là thuộc tính dẫn xuất, trigger 2.2.2 tự nâng hạng.
>    Nếu tách bảng thì mỗi lần lên hạng phải xoá dòng ở bảng con này và thêm vào bảng con khác.
>    Đổi loại phòng chiếu hay loại ghế cũng vậy.
> 3. Các trigger nghiệp vụ (phòng standard không lắp ghế deluxe, phòng 4DX không lắp sweetbox, giá theo hạng thẻ…)
>    chỉ cần đọc một cột thay vì JOIN 3–4 bảng con.
>
> **Đánh đổi:** các thuộc tính riêng của lớp con (`armrest_type`, `recline_angle`, `concierge`, `lounge_access`,
> `screen_size`…) chưa được lưu. Nếu cần, có thể thêm chúng thành cột cho phép NULL ở bảng cha, kèm CHECK
> theo cột phân loại.

### 1.2 Số dòng dữ liệu mẫu (sau khi nạp `02_sample_data`, trước khi chạy demo)

`booking 14 · booking_combo 6 · booking_detail 21 · cinema 7 · cinema_image 8 · combo 6 ·
corporate_client 5 · fixed_amount_promo 5 · format 6 · free_combo_promo 5 · invoice_receiver 7 ·
membership 5 · movie 6 · movie_actor 12 · movie_format 12 · movie_genre 12 · movie_image 8 ·
offline_payment 5 · online_payment 6 · payment 11 · percentage_promo 5 · point_transaction 9 ·
promotion 15 · promotion_combo 6 · promotion_condition 11 · room 31 · seat 3276 · seat_type 5 ·
showtime 10 · users 9`

> Các file demo `user/06` và `showtime/06` có commit dữ liệu thật (thêm 1 user, 1 thẻ, 1 giao dịch điểm,
> 1 suất chiếu). Vì vậy nên demo trên **một DB riêng**, không chạy trên DB mà app đang dùng để demo Phần 3.

### 1.3 Ghi chú khác
- Hạn nộp trên LMS (05/12 cho CC04, 06/12 cho A01) **đã qua**. Nếu chưa nộp, cần liên hệ giảng viên.

---

## 2. Trả lời từng yêu cầu của đề (`doc-2.md`)

> Mục này đi theo **đúng thứ tự câu hỏi trong đề**, mỗi câu trả lời cho cả 5 module. Có thể chép gần như nguyên văn
> vào báo cáo. Khi vấn đáp, thầy có thể hỏi bất kỳ ai về bất kỳ module nào, nên **ai cũng phải đọc hết mục này**.

### Đề 1.1 — Cài đặt TẤT CẢ bảng của BTL1, với khoá chính, khoá ngoại, ràng buộc dữ liệu và ràng buộc ngữ nghĩa

**Trả lời:**
- Database có **30 bảng**, chia vào 5 module. Mỗi module có file `01_*_schema.sql` chứa `CREATE TABLE`, PK, FK, `UNIQUE`, `CHECK`.
- Toàn bộ bảng độc lập của Mapping BTL1 đều có, kể cả 3 bảng bổ sung lần này: `CINEMA_IMAGE`, `CORPORATE_CLIENT`, `INVOICE_RECEIVER`.
  11 bảng lớp con được gộp vào bảng cha bằng cột phân loại; lý do ghi ở **mục 1.1** phía trên.
- **Ràng buộc dữ liệu** (kiểm được trên một dòng) đều viết bằng `CHECK`/`NOT NULL`/`UNIQUE` ngay trong `CREATE TABLE`. Ví dụ:
  - User: email đúng regex; `cgv_points >= 0`; MST `^[0-9]{10}(-[0-9]{3})?$`; tên công ty, người đại diện ≥ 2 ký tự.
  - Movie: thời lượng 15–480 phút; nhãn tuổi thuộc `P, K, C13, C16, C18, T13, T16, T18`; `end_date >= release_date`.
  - Cinema: vĩ độ ∈ [-90, 90], kinh độ ∈ [-180, 180]; URL ảnh rạp bắt đầu bằng http(s).
  - Showtime: `end_time > start_time`; một suất ≤ 6 giờ; `0 < base_price ≤ 1.000.000`; phim không phải tiếng Việt thì bắt buộc có phụ đề.
  - Booking: số tiền không âm; điều kiện khuyến mãi hợp lệ (`min_tickets >= 1`…).
- **Ràng buộc ngữ nghĩa** cần đọc dòng khác hoặc bảng khác (số dư điểm, lịch phòng chiếu, ghế đã đặt, loại phòng…) thì
  dùng **TRIGGER**; xem đề 2.2.1.
- **Tuân thủ lưu ý của đề** ("ràng buộc kiểm được trong câu lệnh tạo bảng thì không kiểm bằng trigger"):
  không trigger nào kiểm lại điều mà `CHECK` đã kiểm được. Các procedure 2.1 có kiểm tra lại một số điều kiện
  giống `CHECK`, nhưng chỉ để **trả về thông báo lỗi tiếng Việt cụ thể** (đề 2.1 yêu cầu). `CHECK` vẫn là lớp bảo vệ
  cuối cùng nếu ai đó `INSERT` thẳng vào bảng.

### Đề 1.2 — Dữ liệu mẫu có ý nghĩa, ít nhất 5 dòng mỗi bảng

**Trả lời:** bảng nào cũng ≥ 5 dòng (số liệu ở **mục 1.2**). Dữ liệu mô phỏng nghiệp vụ thật:
- 7 cụm rạp ở TP.HCM; 31 phòng; 3.276 ghế gồm standard/vip/deluxe/sweetbox.
- 6 phim thật (Dune 2, Inside Out 2, Mai, Exhuma…), kèm một phim ngắn để demo trigger "phim < 60 phút không gắn định dạng cao cấp".
- 10 suất chiếu: có suất đã chiếu (để thống kê doanh thu) và suất trong tương lai (để còn đặt vé được).
- 14 đơn vé ở các trạng thái pending/confirmed/refunded/cancelled, có thanh toán online và offline, có đơn dùng khuyến mãi.
- 9 giao dịch điểm. Hạng thẻ và số dư **do trigger tự tính**, không gõ tay.

Dữ liệu được nạp **sau** khi tạo trigger, nên mọi dòng mẫu cũng phải qua kiểm tra của trigger. Đây là bằng chứng dữ liệu nhất quán.

---

### Đề 2.1 — Procedure INSERT / UPDATE / DELETE trên MỘT bảng, kiểm tra dữ liệu, thông báo lỗi cụ thể

Mỗi module chọn một bảng chính. Đề lấy ví dụ "tuổi > 18, định dạng SĐT/email, lương < lương quản lý"; dưới đây là
các kiểm tra tương ứng trong từng module, kèm **thông báo lỗi thật** do procedure in ra.

| Module | Bảng | Procedure | Kiểm tra chính (ví dụ thông báo lỗi) |
|---|---|---|---|
| 1 User | `users` | `sp_insert_user`, `sp_update_user`, `sp_delete_user` | Tên ≥ 2 ký tự; mã, email không trùng; email đúng định dạng; SĐT 10–11 số; **tuổi ≥ 13**; role hợp lệ. Ví dụ: *"Lỗi độ tuổi: Khách hàng sinh ngày … hiện 10 tuổi, chưa đủ 13 tuổi để tạo tài khoản cá nhân!"*. Tạo user thì tự cấp thẻ hội viên. |
| 2 Movie | `movie` | `sp_insert_movie`, `sp_update_movie`, `sp_delete_movie` | Tên ≥ 2 ký tự, mô tả ≥ 10 ký tự, thời lượng 15–480 phút, nhãn tuổi, trạng thái, ngày kết thúc ≥ ngày khởi chiếu, không trùng (tên + năm), URL trailer/poster, định dạng tồn tại. Ví dụ: *"Thời lượng phim (5) không hợp lệ. Phim chiếu rạp phải từ 15 đến 480 phút."* |
| 3 Cinema | `cinema` | `sp_insert_cinema`, `sp_update_cinema`, `sp_delete_cinema` | Tên ≥ 2 ký tự và không trùng, địa chỉ, SĐT 8–15 chữ số, toạ độ, link Google Maps, URL ảnh. Ví dụ: *"Lỗi tọa độ [lat]: Vĩ độ 95 nằm ngoài phạm vi hợp lệ [-90, 90]!"* |
| 4 Showtime | `showtime` | `sp_insert_showtime`, `sp_update_showtime`, `sp_delete_showtime` | Phim và phòng tồn tại, đang hoạt động; giờ chiếu trong tương lai; giờ kết thúc sau giờ bắt đầu; **khung giờ ≥ thời lượng phim** (tương tự ví dụ "lương < lương quản lý": so với dữ liệu bảng khác); giá vé; trạng thái ban đầu. Ví dụ: *"Lỗi nghiệp vụ: Suất chiếu ngắn hơn thời lượng phim "Dune…" (166 phút)!"* |
| 5 Booking | `booking` | `sp_insert_booking`, `sp_update_booking`, `sp_delete_booking` | Mã đơn không trùng; khách tồn tại và không bị khoá; số tiền, điểm không âm; khuyến mãi còn hiệu lực và đủ điều kiện; thông tin hoá đơn đúng chủ; **chuyển trạng thái hợp lệ** (pending → confirmed → refunded…). Ví dụ: *"Chính sách không hoàn huỷ: Đơn vé … đã xác nhận thanh toán ("confirmed"), chỉ có thể chuyển sang "refunded"…"* |

Tất cả thông báo có tiền tố phân loại (`Lỗi nhập liệu`, `Lỗi ràng buộc`, `Lỗi nghiệp vụ`, `Không tìm thấy`…) và ghi
**giá trị sai** người dùng đã nhập, chứ không phải câu chung chung kiểu "Data entry error!".

#### Đề 2.1 (tiếp) — DELETE: khi nào cho xoá, khi nào từ chối, vì sao cần, mục đích là gì

> Đề yêu cầu: *"For DELETE procedure, specify when deletion is allowed or disallowed, and why it's necessary,
> what is its purpose?"* Mỗi người phải trả lời được **cả 5 thủ tục**, không chỉ của module mình.

**Nguyên tắc chung (nói trước khi đi vào từng module):**
1. **Mục đích của DELETE là gỡ dữ liệu không còn dùng nữa** (nhập sai, ngừng kinh doanh, khách rời hệ thống)
   **mà không làm hỏng dữ liệu khác**: không để vé đã bán thành vé "mồ côi", không làm sai doanh thu hay sổ điểm.
2. **Không cho xoá khi bản ghi còn "đang sống" trong nghiệp vụ**: còn suất chiếu mở bán, còn vé hợp lệ,
   còn tiền/điểm của khách. Xoá lúc đó sẽ làm khách mất vé đã mua hoặc mất tài sản.
3. **Không cho xoá khi bản ghi là chứng từ** (đơn đã thanh toán, đã hoàn tiền): kế toán và đối soát cần giữ
   nguyên vẹn.
4. **Xoá mềm là mặc định** (`deleted_at = now()`, kèm `is_active = FALSE` nếu bảng có cột này): dòng vẫn còn,
   nên khoá ngoại từ lịch sử (đơn vé, giao dịch điểm, thống kê doanh thu) không bị gãy, và có thể khôi phục khi
   xoá nhầm. Mọi truy vấn nghiệp vụ lọc `deleted_at IS NULL`. **Xoá cứng** chỉ dùng khi chắc chắn không có lịch sử
   nào tham chiếu tới (phim chưa từng có suất chiếu, rạp chưa từng có suất chiếu hay vé).
5. Mỗi lần từ chối đều `RAISE EXCEPTION` kèm **lý do và cách xử lý** (ví dụ "hãy huỷ/hoàn vé trước"), để người
   dùng biết phải làm gì tiếp.

##### `sp_delete_user` (Module 1)

| | Điều kiện | Lý do |
|---|---|---|
| ❌ Từ chối | Không tồn tại / đã xoá | Báo lỗi rõ ràng thay vì "thành công" mà không làm gì |
| ❌ Từ chối | Còn đơn `pending` (đang giữ ghế), hoặc đơn `confirmed` cho suất **chưa chiếu** | Khách đang có quyền lợi chưa dùng (ghế đang giữ, vé đã trả tiền). Xoá tài khoản thì khách mất vé và không thể soát vé. Phải huỷ/hoàn vé trước. |
| ❌ Từ chối | `membership.cgv_points > 0` | Điểm là tài sản của khách (quy đổi được thành tiền). Xoá thì khách mất điểm. Phải dùng hết, hoặc cho điểm hết hạn, trước khi xoá. |
| ✅ Cho xoá | Không còn vé chưa dùng và không còn điểm. Vé của suất **đã chiếu** không chặn. | Vé đã dùng chỉ còn là lịch sử. |
| Cách xoá | **Xoá mềm** `users` + vô hiệu hoá `membership` | Đơn vé cũ, giao dịch điểm, báo cáo chi tiêu theo hạng thẻ vẫn tham chiếu `user_id`. Xoá cứng sẽ gãy FK hoặc làm mất doanh thu lịch sử. |

Demo: `user/06` case **1.5** ("Khách hàng hiện có 2 đơn đặt vé đang giữ chỗ hoặc vé đã thanh toán…").

##### `sp_delete_movie` (Module 2)

| | Điều kiện | Lý do |
|---|---|---|
| ❌ Từ chối | Không tồn tại / đã xoá | — |
| ❌ Từ chối | Còn suất chiếu `open`, `upcoming` hoặc `full` | Phim đang bán vé hoặc sắp chiếu. Xoá thì khách đã mua vé có suất chiếu trỏ tới phim không còn, và lịch chiếu bị sai. Phải huỷ hoặc chờ các suất kết thúc. |
| ✅ Xoá **cứng** | Phim **chưa từng** có suất chiếu nào | Không có lịch sử nào tham chiếu, nên xoá hẳn cho sạch (thường là phim nhập sai). |
| ✅ Xoá **mềm** | Có suất chiếu nhưng tất cả đã `ended`/`cancelled` | Giữ phim để thống kê doanh thu theo phim (`sp_stat_showtimes_by_movie`, `sp_report_movie_performance`) vẫn hiển thị đúng tên phim. Đồng thời chuyển `status = 'inactive'` để không bán tiếp. |

Demo: `movie/06` test **1.3** (xoá cứng phim vừa tạo), **1.4d** (UUID không tồn tại), **1.4e** (phim *Dune* còn 3 suất đang bán → bị chặn).

##### `sp_delete_cinema` (Module 3)

| | Điều kiện | Lý do |
|---|---|---|
| ❌ Từ chối | Không tồn tại / đã xoá | — |
| ❌ Từ chối | Rạp còn **đang hoạt động** (`is_active = TRUE`) | Quy trình hai bước: ngưng hoạt động trước (ngừng nhận lịch chiếu mới), rồi mới xoá. Tránh xoá nhầm một rạp đang kinh doanh chỉ bằng một lệnh. |
| ❌ Từ chối | Có phòng còn **suất chiếu** chưa xoá | Suất chiếu (và vé của suất đó) trỏ tới phòng/ghế của rạp. Xoá rạp sẽ làm vé mồ côi và sai lịch chiếu. |
| ❌ Từ chối xoá **cứng** | Có bất kỳ suất chiếu nào (kể cả đã xoá mềm), hoặc ghế đã gắn với `booking_detail` | Xoá cứng sẽ vi phạm FK từ lịch sử vé. |
| ✅ Cho xoá | Rạp đã ngưng và không còn suất chiếu | — |
| Cách xoá | Mặc định **xoá mềm dây chuyền** `seat → room → cinema`; xoá cứng chỉ khi `p_hard_delete = TRUE` và qua được các kiểm tra trên | Xoá mềm cả phòng và ghế để không còn ai gán được suất chiếu hay đặt vé vào phòng của rạp đã xoá. Partial unique index cho phép dùng lại tên rạp sau khi xoá mềm. |

Demo: `cinema_room_seat/06` vòng đời rạp (xoá mềm, ẩn bản ghi, chặn thêm phòng, dùng lại tên, xoá cứng) và **1.3c** (xoá rạp đang hoạt động → bị chặn).

##### `sp_delete_showtime` (Module 4)

| | Điều kiện | Lý do |
|---|---|---|
| ❌ Từ chối | Không tồn tại / đã xoá | — |
| ❌ Từ chối | Suất đã `ended` | Cần giữ để thống kê doanh thu và lấp đầy theo phim/rạp. |
| ❌ Từ chối | Suất **đã bắt đầu** (`start_time <= now()`) | Đang chiếu hoặc đã chiếu: khách đã vào rạp, không thể "rút" suất chiếu. |
| ❌ Từ chối | Còn vé hợp lệ (`fn_showtime_sold_seats > 0`: vé `confirmed` hoặc đơn `pending` chưa hết hạn giữ ghế) | Khách đã mua hoặc đang giữ ghế. Phải huỷ/hoàn vé trước để khách được hoàn tiền. |
| ✅ Cho xoá | Suất trong tương lai, chưa có vé hợp lệ | Thường là xếp lịch sai. |
| Cách xoá | **Xoá mềm** + `is_active = FALSE` | Giữ dấu vết lịch đã xếp. **Thêm một lớp bảo vệ:** trigger `trg_showtime_validate` cũng chặn `UPDATE … SET deleted_at` trực tiếp khi suất còn vé, nên không lách được procedure. |

Demo: `showtime/06` **1.5a** (suất đã qua giờ chiếu), **1.5b** (không tồn tại), **1.5c** (xoá thành công), **6.2a** (xoá mềm trực tiếp suất có 3 vé → trigger chặn).

##### `sp_delete_booking` (Module 5)

| | Điều kiện | Lý do |
|---|---|---|
| ❌ Từ chối | Không tồn tại / đã xoá | — |
| ❌ Từ chối | Đơn `confirmed` | Là **chứng từ doanh thu** và căn cứ soát vé. Muốn huỷ thì đi luồng huỷ/hoàn tiền (`sp_update_booking`), không xoá. |
| ❌ Từ chối | Đơn `refunded` | Hồ sơ hoàn tiền cần lưu để đối soát (`fn_reconcile_daily_booking_payments`). |
| ❌ Từ chối | Có `payment` trạng thái `success` hoặc `refunded` | Tiền đã thực sự di chuyển, nên phải giữ nguyên dấu vết, bất kể trạng thái đơn. |
| ✅ Cho xoá | Đơn `pending`, `cancelled`, `expired` chưa có thanh toán thành công | Đơn bỏ dở, không phát sinh tiền. |
| Cách xoá | **Xoá mềm** đơn, payment, combo, chi tiết vé; `booking_detail.status = 'cancelled'` để **nhả ghế**; đơn `pending` chuyển `cancelled` | Nhả ghế thì trigger 2.2.2 của Showtime tăng lại `available_seats`. Với đơn `pending`, procedure **hoàn lại** lượt dùng khuyến mãi (`used_count - 1`) và điểm đã đổi (giao dịch `refund`), để khách không bị mất quyền lợi khi đơn bị xoá. Có `FOR UPDATE` để không xoá trùng với lúc đơn đang được thanh toán. |

Demo: `booking/06` test **1.1** (tạo → sửa → xoá mềm đơn pending), test chặn xoá đơn **confirmed** `BK2026000001`.

**Câu trả lời mẫu 30 giây khi bị hỏi:**
> "DELETE dùng để gỡ dữ liệu không còn dùng nữa mà không làm hỏng dữ liệu khác. Thủ tục từ chối trong hai nhóm
> trường hợp: bản ghi còn đang dùng trong nghiệp vụ (suất còn vé, phim còn suất bán, khách còn vé hoặc điểm), hoặc
> bản ghi là chứng từ tài chính (đơn đã thanh toán, đã hoàn tiền). Khi được phép thì mặc định xoá mềm, để khoá
> ngoại và lịch sử doanh thu vẫn đúng và có thể khôi phục. Xoá cứng chỉ khi chắc chắn không có gì tham chiếu,
> ví dụ phim chưa từng có suất chiếu."

---

### Đề 2.2.1 — Một ràng buộc nghiệp vụ cần trigger: những thao tác DML nào có thể vi phạm, và trigger kiểm tra

Đề hỏi 3 ý: **(a)** ràng buộc là gì (và vì sao không dùng `CHECK` được), **(b)** DML nào có thể làm vi phạm,
**(c)** trigger nào kiểm tra. Mỗi module trả lời như sau.

#### Module 1 — Không đổi/trừ điểm vượt số dư thẻ
- **(a)** Một giao dịch `redeem`, `expire` (hoặc `adjust` âm) không được trừ nhiều hơn `membership.cgv_points` hiện có.
  Số điểm nằm ở dòng giao dịch, còn số dư nằm ở **bảng khác** (`membership`), nên `CHECK` không làm được.
- **(b)** `INSERT point_transaction` (giao dịch trừ điểm). `UPDATE`/`DELETE point_transaction` bị cấm hẳn bởi
  `trg_point_transaction_append_only` (sổ cái chỉ thêm), nên không thể vi phạm qua đường đó.
  `UPDATE membership.cgv_points` xuống âm thì `CHECK (cgv_points >= 0)` đã chặn.
- **(c)** `trg_check_redeem_point_balance` — `BEFORE INSERT ON point_transaction`.
  Ví dụ lỗi: *"Vi phạm nghiệp vụ đổi điểm: Hội viên [...] hiện chỉ có 120 điểm, không đủ để đổi 500 điểm!"*

#### Module 2 — Phim ngắn (< 60 phút) không được gắn định dạng cao cấp (phụ thu ≥ 50.000đ); không dùng định dạng đã ngừng
- **(a)** Thời lượng nằm ở `movie`, phụ thu nằm ở `format`, quan hệ gắn nằm ở `movie_format`: ràng buộc trải trên **3 bảng**.
- **(b)** Ba hướng có thể vi phạm:
  - `INSERT/UPDATE movie_format`: gắn định dạng cao cấp hoặc định dạng đã ngừng cho phim ngắn.
  - `UPDATE format` (`surcharge`, `is_active`): nâng phụ thu của định dạng đang gắn với phim ngắn.
  - `UPDATE movie.duration_minutes`: rút ngắn phim đang có định dạng cao cấp xuống < 60 phút.
  - Kèm theo: `UPDATE movie` (`status`, `release_date`, `end_date`) không được mâu thuẫn với suất chiếu đã xếp.
- **(c)** `trg_validate_movie_format` (`BEFORE INSERT OR UPDATE ON movie_format`), `trg_validate_format_update`
  (`BEFORE UPDATE OF surcharge, is_active ON format`), `trg_validate_movie_update_schedule`
  (`BEFORE UPDATE OF status, release_date, end_date, duration_minutes ON movie`).

#### Module 3 — Loại ghế phải tương thích với loại phòng
- **(a)** Phòng `standard` không lắp ghế `deluxe`; phòng `4dx` không lắp ghế `sweetbox` (xung đột hệ thống rung).
  Loại phòng nằm ở `room`, loại ghế ở `seat_type`, ghế ở `seat`: **3 bảng**.
- **(b)** Ba hướng có thể vi phạm:
  - `INSERT/UPDATE seat` (`room_id`, `seat_type_id`, `deleted_at`): lắp ghế sai loại, chuyển ghế sang phòng khác, khôi phục ghế.
  - `INSERT/UPDATE room` (`room_type`, `cinema_id`, `deleted_at`): đổi loại phòng khi bên trong đang có ghế không hợp.
  - `UPDATE seat_type` (`code`, `is_active`, `deleted_at`): đổi mã loại ghế, hoặc tắt loại ghế đang được dùng.
- **(c)** `trg_seat_room_compat`, `trg_room_type_change_compat`, `trg_seat_type_code_change_compat`.
  Ví dụ lỗi: *"VI PHẠM NGHIỆP VỤ: Không thể chuyển phòng "…" sang "4dx" vì bên trong đang có 12 ghế đôi sweetbox!"*

#### Module 4 — Suất chiếu hợp lệ: không chồng lịch trong cùng phòng, đúng lịch phim và định dạng phim
- **(a)** Các ràng buộc:
  - Hai suất cùng phòng phải cách nhau ≥ 15 phút (dọn phòng): phải so với **các dòng khác** của cùng bảng.
  - Không chiếu trước ngày khởi chiếu: so với bảng `movie`.
  - Định dạng của suất phải thuộc `movie_format` của phim.
  - Suất đã có vé thì không được đổi phim, phòng, giờ; không được huỷ hay xoá.
- **(b)** `INSERT showtime`; `UPDATE showtime` (`movie_id`, `format_id`, `room_id`, `start_time`, `end_time`, `status`,
  `deleted_at`). Từ phía bảng khác: `DELETE/UPDATE movie_format` và `UPDATE format` (`is_active`, `deleted_at`) khi
  định dạng đang được suất chiếu tương lai sử dụng.
- **(c)** `trg_showtime_validate` (`BEFORE INSERT OR UPDATE OF … ON showtime`), `trg_movie_format_in_use`, `trg_format_in_use`.

#### Module 5 — Một ghế chỉ bán một lần mỗi suất, và không để trống một ghế lẻ
- **(a)** Hai ràng buộc:
  - Một ghế trong một suất chỉ thuộc **một** vé còn hiệu lực. Ghế nằm ở `booking_detail`, suất chiếu nằm ở `booking`,
    nên phải so các dòng khác (`UNIQUE` không biểu diễn được "chỉ tính vé còn hiệu lực").
  - Không để trống đúng một ghế giữa hai ghế đã bán.
- **(b)** Các thao tác có thể vi phạm:
  - `INSERT booking_detail`.
  - `UPDATE booking_detail` (`seat_id`, `booking_id`, `status`, `deleted_at`): đổi ghế hoặc khôi phục vé.
  - `UPDATE booking` (`status`, `expire_at`, `showtime_id`, `deleted_at`): mở lại một đơn đã huỷ/hết hạn trong khi
    ghế đã bị người khác mua.
- **(c)** `TRG_prevent_seat_double_booking` (`BEFORE INSERT OR UPDATE ON booking_detail`),
  `TRG_prevent_booking_reactivation_conflict` (`BEFORE UPDATE ON booking`), `TRG_check_single_seat_gap_detail/_booking`
  (**CONSTRAINT TRIGGER DEFERRABLE INITIALLY DEFERRED**: kiểm tra lúc COMMIT, vì khách chọn nhiều ghế trong một giao dịch).

---

### Đề 2.2.2 — Một thuộc tính dẫn xuất: những DML nào làm nó thay đổi, và trigger tính nó

Đề nhấn mạnh: **nếu A được tính từ một thuộc tính dẫn xuất B, thì phải tính B trước**, không được giả định B có sẵn.
Cả 5 module đều có chuỗi B → A và tính B trước trong cùng trigger.

| Module | B (tính trước) | A (tính sau, từ B) | DML làm thay đổi | Trigger |
|---|---|---|---|---|
| 1 User | `membership.cgv_points`, `total_points_earned` (cộng/trừ theo giao dịch) | `membership.tier`: tổng điểm tích luỹ ≥ 1000 → vip, ≥ 3000 → vvip | `INSERT point_transaction` (earn, bonus, refund, redeem, expire, adjust); `UPDATE/DELETE point_transaction` bị cấm (sổ cái chỉ thêm) | `trg_update_membership_derived_attributes` (`BEFORE INSERT`), đồng thời ghi `balance_after`; `trg_point_transaction_append_only` (`BEFORE UPDATE OR DELETE`) báo lỗi |
| 2 Movie | `movie.total_formats` (COUNT định dạng), `max_format_surcharge` (MAX phụ thu) | `movie.movie_tier` (blockbuster / featured / standard) | `INSERT/UPDATE/DELETE movie_format`; `UPDATE format` (`surcharge`, `is_active`, `deleted_at`) | `trg_sync_movie_stats_from_movie_format`, `trg_sync_movie_stats_from_format` |
| 3 Cinema | `room.total_seats` (COUNT ghế chưa xoá) | `cinema.total_rooms`, `cinema.total_capacity` (SUM `total_seats`) | `INSERT/DELETE seat`, `UPDATE seat` (`room_id`, `deleted_at`); `INSERT/DELETE room`, `UPDATE room` (`cinema_id`, `total_seats`, `deleted_at`) | `trg_seat_update_room_total_seats` → `trg_room_update_cinema_stats`. `trg_room_protect_total_seats` chặn sửa tay `total_seats`. |
| 4 Showtime | `showtime.available_seats` (sức chứa − ghế đã bán) | `showtime.status`: `full` khi hết ghế, trở về trạng thái cũ khi có ghế lại | `INSERT showtime`, `UPDATE showtime.room_id`; `INSERT/DELETE/UPDATE booking_detail`; `UPDATE/DELETE booking`; `INSERT/DELETE/UPDATE seat` (đổi sức chứa phòng) | `trg_showtime_init_seats`, `trg_booking_detail_seats`, `trg_booking_seats`, `trg_booking_delete_seats`, `trg_seat_capacity` |
| 5 Booking | `booking.ticket_total` (SUM giá vé), `combo_total` (SUM combo) | `booking.final_amount` = vé + combo − giảm giá − điểm (không âm) | `INSERT/UPDATE/DELETE booking_detail`; `INSERT/UPDATE/DELETE booking_combo`; `UPDATE booking` (`discount_amount`, `points_used`) | `TRG_sync_booking_ticket_total`, `TRG_sync_booking_combo_total` → `fn_recalculate_booking_totals`; `TRG_sync_booking_derived_fields` |

Chống cập nhật đồng thời: các hàm tính lại khoá dòng cha bằng `SELECT … FOR UPDATE` (phòng, rạp, đơn vé), nên hai
giao dịch song song không ghi đè kết quả của nhau.

> **Câu hỏi bẫy có thể gặp (Module 1):** *"Nếu UPDATE hoặc DELETE một dòng `point_transaction` thì sao?"*
> Trả lời: `point_transaction` là **sổ cái chỉ thêm** (append-only), giống sổ tiết kiệm. Trigger
> `trg_point_transaction_append_only` (`BEFORE UPDATE OR DELETE`) chặn hẳn hai lệnh này và báo lỗi; muốn sửa sai thì
> thêm một giao dịch `adjust`. Vì INSERT là DML duy nhất được phép, trigger 2.2.2 chỉ cần bắt `INSERT`.
> Demo: `DELETE FROM point_transaction WHERE membership_id = '...';` → lỗi *"Lịch sử điểm là sổ cái chỉ thêm…"*,
> thẻ giữ nguyên điểm và hạng (test 2.3 trong `user/06`). Hàm 2.4 `fn_audit_user_point_history` vẫn dùng để đối soát
> `balance_after` nếu dữ liệu bị sửa bằng cách khác (vd: tắt trigger).

---

### Đề 2.3 — Hai procedure chỉ truy vấn, tham số dùng cho WHERE và/hoặc HAVING

Đề yêu cầu:
- (i) một truy vấn JOIN ≥ 2 bảng, có WHERE và ORDER BY;
- (ii) một truy vấn có hàm gộp, GROUP BY, HAVING, WHERE, ORDER BY và JOIN ≥ 2 bảng;
- (iii) ít nhất một procedure liên quan tới bảng ở mục 2.1.

Cả 10 procedure đều trả kết quả qua `INOUT p_refcursor` và **kiểm tra tham số** trước khi chạy.

| Module | (i) JOIN + WHERE + ORDER BY — liên quan bảng 2.1 | (ii) Hàm gộp + GROUP BY + HAVING |
|---|---|---|
| 1 User | `sp_get_users_with_membership(p_province, p_tier)`: `users ⋈ membership`, lọc theo tỉnh và hạng thẻ, sắp theo điểm giảm dần | `sp_report_user_spending_by_tier(p_tier, p_min_total_spent)`: `users ⋈ membership ⋈ booking`, COUNT/SUM chi tiêu theo khách, **HAVING SUM ≥ p_min_total_spent**, sắp theo tổng chi |
| 2 Movie | `sp_get_movies_with_formats(p_keyword, p_age_rating, p_format_name, p_status, p_sort_by)`: `movie ⋈ movie_format ⋈ format` (+ thể loại) | `sp_report_movie_performance(p_age_rating, p_format_name, p_from_date, p_to_date, p_min_formats, p_min_revenue)`: số định dạng, doanh thu theo phim; **HAVING số định dạng ≥ p_min_formats và doanh thu ≥ p_min_revenue** |
| 3 Cinema | `sp_search_cinema_rooms(p_city, p_ward, p_room_type, p_is_active, p_search, p_sort_by, p_sort_dir)`: `cinema ⋈ room` | `sp_report_cinema_capacity(p_city, p_room_type, p_min_seats)`: `cinema ⋈ room ⋈ seat ⋈ seat_type`, COUNT ghế, AVG phụ thu; **HAVING COUNT ≥ p_min_seats** |
| 4 Showtime | `sp_search_showtimes(p_keyword, p_cinema_id, p_room_id, p_from, p_to, p_status, p_max_price, p_sort_by, p_sort_dir)`: `showtime ⋈ movie ⋈ room ⋈ cinema ⋈ format`, **đây là procedure màn hình Phần 3 gọi** | `sp_stat_showtimes_by_movie(p_from, p_to, p_cinema_id, p_min_showtimes, p_min_revenue)`: COUNT suất, SUM doanh thu, MIN giá theo phim; **HAVING số suất ≥ … và doanh thu ≥ …** |
| 5 Booking | `sp_get_user_booking_history(p_user_id, p_status_filter, p_search, p_sort_by, p_sort_dir)`: `booking ⋈ users ⋈ showtime ⋈ movie ⋈ room ⋈ cinema` (+ promotion) | `sp_report_showtime_revenue(p_from_date, p_to_date, p_min_revenue, p_movie_name)`: doanh thu theo suất chiếu; **HAVING SUM(final_amount) ≥ p_min_revenue** |

Ví dụ kiểm tra tham số: khoảng ngày ngược (*"Lỗi khoảng ngày: Thời điểm bắt đầu … không được lớn hơn thời điểm kết thúc…"*),
ngưỡng HAVING âm, cột/chiều sắp xếp không nằm trong danh sách cho phép, trạng thái hoặc loại phòng sai.

**Vì sao không bị trừ điểm "trùng lặp":** trong mỗi module, (i) là danh sách chi tiết theo bộ lọc, còn (ii) là báo cáo
tổng hợp theo nhóm. Đây là hai mục đích khác nhau, không phải "lọc theo tên" và "lọc theo mã" như ví dụ bị trừ điểm trong đề.

---

### Đề 2.4 — Hai function: có IF và/hoặc LOOP, dùng cursor, có truy vấn lấy dữ liệu, có tham số và kiểm tra tham số

| Module | Function | Cursor + LOOP + IF dùng để làm gì | Tham số và kiểm tra |
|---|---|---|---|
| 1 | `fn_calculate_user_loyalty_voucher(p_user_id)` | Cursor duyệt **10 đơn thành công gần nhất**, cộng số đơn và tổng chi; IF/ELSIF xếp mức % voucher (≥ 5 đơn và ≥ 1,5 triệu…) | NULL; user không tồn tại |
| 1 | `fn_audit_user_point_history(p_membership_id, p_target_year)` | Cursor duyệt giao dịch điểm trong năm, **mô phỏng lại số dư**, IF theo loại giao dịch; đếm số dòng `balance_after` lệch | NULL; năm < 2000 hoặc > năm hiện tại; thẻ không tồn tại |
| 2 | `fn_estimate_movie_ticket_price_range(p_movie_id, p_seat_surcharge)` | Cursor duyệt các định dạng của phim, tính giá min/max; IF xếp mức giá | NULL; phụ thu ghế âm; phim không tồn tại |
| 2 | `fn_evaluate_format_performance(p_format_id, p_target_year)` | **REFCURSOR** duyệt phim dùng định dạng, cộng số suất/doanh thu; IF xếp hạng hiệu quả định dạng | NULL; năm ngoài 2000–2100; định dạng không tồn tại |
| 3 | `fn_calc_room_max_revenue(p_room_id, p_base_price)` | Cursor duyệt từng ghế, IF theo loại ghế + phụ phí loại phòng → doanh thu tối đa một suất | NULL; giá ≤ 0; phòng không tồn tại |
| 3 | `fn_classify_cinema_tier(p_cinema_id)` | Cursor duyệt phòng, đếm phòng cao cấp (IMAX/4DX) và sức chứa; IF/ELSIF phân hạng cụm rạp | NULL; rạp không tồn tại |
| 4 | `fn_showtime_revenue(p_showtime_id, p_include_pending)` | Cursor có tham số duyệt vé của suất; IF bỏ vé huỷ, tính vé confirmed (và pending nếu được yêu cầu) | NULL; suất không tồn tại |
| 4 | `fn_find_next_free_slot(p_room_id, p_date, p_duration_minutes)` | Cursor duyệt các suất trong ngày theo giờ; LOOP tìm **khe trống đầu tiên** đủ dài (cộng 15 phút dọn phòng), trong khung 8h–24h | Phòng không tồn tại; ngày NULL; thời lượng ngoài 1–360 phút |
| 5 | `fn_audit_promotion_discount_impact(p_promotion_id, p_min_booking_amount)` | Cursor duyệt đơn dùng khuyến mãi; IF theo trạng thái, cộng số tiền đã giảm | NULL; ngưỡng âm; khuyến mãi không tồn tại |
| 5 | `fn_reconcile_daily_booking_payments(p_check_date, p_tolerance)` | Cursor duyệt đơn trong ngày; với mỗi đơn truy vấn tổng thanh toán; IF đối soát theo trạng thái (confirmed phải khớp tiền, pending/cancelled phải chưa thu…) | Ngày NULL; sai số âm |

---

### Đề 3.1 / 3.2 / 3.3 — Ứng dụng

| Yêu cầu | Đáp ứng ở đâu |
|---|---|
| 3.1 Màn hình Thêm/Sửa/Xoá cho bảng ở 2.1 | Màn hình **Showtimes** (admin): Thêm → `sp_insert_showtime`, Sửa → `sp_update_showtime`, Xoá → `sp_delete_showtime` |
| 3.2 Danh sách lấy từ procedure 2.3, liên quan bảng 2.1; tìm kiếm, sắp xếp, sửa/xoá trên danh sách, thông báo lỗi cụ thể | Cùng màn hình **Showtimes**: `GET /showtimes` → `CALL sp_search_showtimes` với tham số người dùng nhập (ô tìm kiếm, ô chọn trạng thái, bấm tiêu đề cột để sắp xếp). Lỗi từ procedure/trigger hiện nguyên văn trên giao diện. |
| 3.3 Một màn hình minh hoạ procedure 2.3 khác hoặc function 2.4 | Màn hình **Customers**: cột `% voucher` từ `fn_calculate_user_loyalty_voucher`. Thêm: chức năng **xuất hoá đơn** gọi `sp_issue_booking_invoice` (mục 6). |
| Ứng dụng **kết nối thật** với database ở Phần 1 | Backend NestJS + TypeORM kết nối PostgreSQL (`synchronize: false`, không tự sinh bảng). Database được tạo bằng chính các file SQL của Phần 1, qua `DbInitService` (API `POST /db/init`) hoặc chạy `psql` theo mục 3 |

Chi tiết kịch bản bấm ở **mục 4**.

---

### Ghi chú chung của đề

- **"Mỗi thành viên phải viết ít nhất một câu lệnh ở Phần 2":** mỗi người phụ trách một module, gồm đủ 2.1, 2.2.1,
  2.2.2, 2.3, 2.4. Trong báo cáo ghi rõ: Module 1 — …, Module 2 — Nguyễn Gia Bảo (2452127), Module 3 — …, Module 4 — …,
  Module 5 — … (**điền tên và MSSV**).
- **"Không trùng lặp nội dung":** mỗi module thao tác trên bảng khác nhau, và hai procedure/function trong cùng module có
  mục đích khác nhau (danh sách vs. báo cáo; tính giá vs. đánh giá hiệu quả…).
- **"Dữ liệu demo đủ và có ý nghĩa":** mỗi module có file `06_*_demo_tests.sql` chạy được từ đầu đến cuối, gồm cả
  trường hợp thành công lẫn bị chặn, in thông báo lỗi thật (xem mục 3).
- **"Thành viên không hiểu phần của người khác sẽ bị trừ điểm":** mỗi người đọc hết mục 2 này và tự trả lời được
  3 câu của 2.2.1 và 2.2.2 cho cả 5 module.

---

## 3. Kịch bản demo trên SQL (buổi vấn đáp)

Tạo DB demo riêng:

```bash
createdb btl2_demo
```

```bash
cd demo-sql/sql && for stage in 01 03 04 05 02; do for m in user cinema_room_seat movie showtime booking; do psql -X -q -v ON_ERROR_STOP=1 -d btl2_demo -f $m/${stage}_*.sql; done; done
```

Sau đó mở từng `<module>/06_*_demo_tests.sql` và chạy **từng khối** theo thứ tự mục
2.1 → 2.2.1 → 2.2.2 → 2.3 → 2.4. Mỗi khối in kết quả kèm **thông báo lỗi tiếng Việt cụ thể**.
Đây là bằng chứng cho yêu cầu "meaningful error messages".

Gọi procedure 2.3 (trả về REFCURSOR) trong psql:

```sql
BEGIN;
CALL sp_search_showtimes(p_keyword => 'dune', p_sort_by => 'base_price', p_sort_dir => 'DESC', p_refcursor => 'c1');
FETCH ALL FROM c1;
COMMIT;
```

Gợi ý cho thầy xem 2.2.2 (mỗi module một lệnh, so sánh trước/sau):
- **User:** `INSERT` giao dịch `earn 900` vào thẻ `CGV-MB-001` → `tier` đổi standard → vip.
- **Cinema:** thêm/xoá 1 ghế → `room.total_seats` rồi `cinema.total_capacity` đổi theo.
- **Booking:** thêm 1 `booking_detail` / `booking_combo` → `ticket_total`/`combo_total` rồi `final_amount` đổi theo.
- **Showtime:** thêm vé → `available_seats` giảm; hết ghế → `status = 'full'`.

## 4. Kịch bản demo ứng dụng (Phần 3)

1. Khởi động backend `demo-sql` (`npm run start:dev`) trên DB vừa tạo; khai báo `WHITE_LIST` chứa địa chỉ
   frontend (nếu không, trình duyệt bị chặn CORS). Sau đó chạy frontend `silver-screen-cinema-suite`.
2. **3.1 + 3.2: màn hình Showtimes** (bảng `showtime` là bảng của mục 2.1 module Showtime):
   - Danh sách lấy từ `GET /showtimes` → `CALL sp_search_showtimes(...)` (procedure 2.3) với tham số người dùng
     nhập: ô tìm kiếm (tên phim/rạp/phòng/định dạng, gõ không dấu cũng được), lọc trạng thái, bấm tiêu đề cột để sắp xếp.
   - Thêm → `sp_insert_showtime`; Sửa (chọn dòng) → `sp_update_showtime`; Xoá (chọn dòng) → `sp_delete_showtime`.
   - Cố tình gây lỗi để hiện thông báo cụ thể: đặt suất trùng giờ với suất khác cùng phòng (trigger 2.2.1),
     giá vé 0đ, khung giờ ngắn hơn thời lượng phim, xoá suất đã có vé.
3. **3.3: màn hình Customers:** cột `% voucher` lấy từ `fn_calculate_user_loyalty_voucher` (function 2.4).
   Có thể mở thêm Swagger cho `GET /showtimes/stat-by-movie` (procedure 2.3 có HAVING) và
   `GET /showtimes/function/free-slot` (function 2.4).
4. **Không** demo 3.2 bằng các màn hình Movies, Customers, Cinema (danh sách lấy bằng TypeORM, không qua procedure)
   hay Bookings (chỉ xem, không chọn cột sắp xếp).
5. Nếu còn thời gian: đặt vé bên giao diện khách để minh hoạ trigger chống trùng ghế, chống để trống 1 ghế lẻ,
   trigger tính `final_amount`, rồi **xuất hoá đơn** (mục 6).

## 5. Câu hỏi vấn đáp hay gặp: trả lời ngắn

- **Vì sao ràng buộc X dùng trigger mà không dùng CHECK?** CHECK chỉ thấy các cột của dòng đang ghi.
  Các ràng buộc ở 2.2.1 đều phải đọc bảng khác hoặc dòng khác (số dư điểm, lịch phòng, ghế đã đặt, loại phòng).
- **Vì sao xoá mềm?** Để giữ khoá ngoại và lịch sử (doanh thu, kế toán, đối soát). Bản ghi đã xoá bị loại
  khỏi truy vấn bằng `deleted_at IS NULL`.
- **Thứ tự tính dẫn xuất B → A?** Trigger tính B (đếm/cộng từ bảng con) trước, rồi dùng chính giá trị B vừa tính
  để suy ra A, trong cùng một hàm, có khoá `FOR UPDATE`. Không giả định B đã có sẵn.
- **Vì sao kiểm tra ghế lẻ phải DEFERRABLE?** Khách chọn A1, A2, A3 trong cùng một giao dịch. Nếu kiểm tra ngay
  sau từng dòng thì A1 + A3 tạm thời bị coi là lỗi. Hoãn đến lúc COMMIT thì không chặn nhầm.
- **Procedure trả dữ liệu thế nào?** Qua tham số `INOUT p_refcursor` (REFCURSOR). Backend mở transaction,
  `CALL` procedure rồi `FETCH ALL` từ cursor; cursor chỉ sống trong transaction đó.
- **Sắp xếp theo cột người dùng chọn có bị SQL injection không?** Không. Procedure không ghép chuỗi SQL động;
  tên cột được so với danh sách cho phép và dùng trong `ORDER BY CASE …`. Giá trị lạ bị từ chối kèm thông báo lỗi.
- **Vì sao cần bảng `cinema_image` khi đã có cột `image_urls`?** Ảnh rạp là thuộc tính đa trị trong ERD, nên
  phải ánh xạ thành bảng riêng. Cột mảng được giữ để app cũ chạy được; trigger giữ hai nơi luôn đồng bộ.
- **Vì sao test cũ báo PASS mà vẫn sai?** Khối `EXCEPTION WHEN OTHERS` bắt mọi lỗi, kể cả lỗi cú pháp gọi
  (truyền hằng vào tham số `INOUT`). Nay test truyền biến và in thông báo lỗi thật để đối chiếu.

---

## 6. Chức năng xuất hoá đơn (`sp_issue_booking_invoice`)

**Mục đích:** gắn thông tin xuất hoá đơn (`INVOICE_RECEIVER`, kèm `CORPORATE_CLIENT` nếu là doanh nghiệp) vào
`BOOKING.invoice_receiver_id`. Đây là nơi các bảng bổ sung ở Mục 1.1 được dùng thật trong nghiệp vụ.

**Hai cách gọi (chọn đúng một):**
- `p_receiver_id`: dùng lại thông tin khách đã lưu.
- `p_billing_address`, `p_billing_email` (+ `p_tax_code`, `p_company_name`, `p_representative`): nhập mới.
  Mã số thuế chưa có thì procedure tự tạo `CORPORATE_CLIENT`; thông tin trùng hệt bản đã lưu thì dùng lại.

**Không cho xuất khi** (mỗi trường hợp có thông báo lỗi riêng):

| Điều kiện | Lý do |
|---|---|
| Đơn không tồn tại / đã xoá | — |
| Trạng thái khác `confirmed` (pending, cancelled, expired, refunded) | Chưa phát sinh doanh thu, hoặc doanh thu đã huỷ/hoàn |
| Tổng tiền 0đ | Trả hết bằng điểm/khuyến mãi, không có gì để xuất |
| Đơn đã có hoá đơn | Mỗi đơn một hoá đơn, tránh kê khai doanh thu hai lần |
| Thông tin đã lưu thuộc khách khác | Không xuất hoá đơn đơn của người này cho người khác |
| MST sai định dạng; MST mới thiếu tên công ty/người đại diện; email, địa chỉ sai | Kiểm tra dữ liệu nhập |
| Vừa chọn thông tin đã lưu vừa nhập thông tin mới | Không rõ ý người dùng |

Procedure khoá dòng booking bằng `FOR UPDATE`, nên hai yêu cầu xuất hoá đơn gửi cùng lúc không thể cùng thành công.

**API:** `GET /bookings/:id/invoice-receivers` (danh sách thông tin đã lưu của chủ đơn),
`POST /bookings/:id/invoice` (gọi procedure). Lỗi nhập liệu trả 400, đơn đã có hoá đơn trả 409.

**Demo SQL:** `sql/booking/06_booking_module_demo_tests.sql`, mục 5 (5.1 thành công, 5.2–5.9 bị chặn).
Dữ liệu mẫu: đơn `BK2026000003` đã có hoá đơn (demo "đã xuất rồi"); đơn `BK2026000006`
(khách USR001, đã thanh toán 90.000đ) để trống, dùng để demo xuất trực tiếp.

**Demo trên app:** mở trang chi tiết vé của đơn `BK2026000006` (màn hình Bookings → Details → "Open ticket page").
Trong ô **Hoá đơn** bấm **Xuất hoá đơn**, sau đó:
1. Tab "Thông tin đã lưu": chọn Công ty Sao Mai hoặc hoá đơn cá nhân.
2. Hoặc tab "Nhập thông tin mới": tick "Xuất hoá đơn cho doanh nghiệp", nhập một MST mới mà bỏ trống tên công ty.
   Dialog hiện đúng thông báo lỗi của procedure.
3. Nhập đủ tên công ty và người đại diện rồi xuất. Ô Hoá đơn chuyển sang "Đã xuất hoá đơn";
   màn hình Bookings (admin) cũng hiện thông tin hoá đơn.

> Đơn chỉ xuất được hoá đơn một lần. Muốn demo lại thì tạo lại DB, hoặc chạy
> `UPDATE booking SET invoice_receiver_id = NULL WHERE booking_code = 'BK2026000006';`.

---

## 7. Checklist trước buổi vấn đáp

- [ ] Xoá và tạo lại DB demo từ bản đã commit (mục 3); xác nhận 0 lỗi.
- [ ] Backend chạy với `WHITE_LIST` đúng địa chỉ frontend; đăng nhập được tài khoản admin.
- [ ] Đơn `BK2026000006` **chưa** có hoá đơn (để demo mục 6).
- [ ] Mỗi thành viên chạy thử khối demo của module mình và đọc được thông báo lỗi.
- [ ] Báo cáo có đoạn giải thích gộp lớp con (mục 1.1) và bảng số dòng dữ liệu (mục 1.2).
- [ ] Mỗi thành viên trả lời được các câu ở mục 5 cho **cả** module của người khác.
- [ ] Điền tên + MSSV từng module vào "Ghi chú chung của đề" (mục 2).
- [ ] Mỗi thành viên nói được điều kiện cho xoá / từ chối / lý do của **cả 5** thủ tục DELETE (mục 2, đề 2.1).
