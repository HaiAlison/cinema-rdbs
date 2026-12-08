-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 03_booking_module_procedures.sql
-- YÊU CẦU:
--   - Mục 2.1: Stored Procedures CRUD (INSERT, UPDATE, DELETE) cho bảng BOOKING
--   - Mục 2.3: 2 Stored Procedures truy vấn dữ liệu trả về REFCURSOR
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- HÀM NỘI BỘ HỖ TRỢ TÍNH TRẦN GIẢM GIÁ THEO BẢNG CHUYÊN BIỆT HÓA EERD
-- (PERCENTAGE_PROMO / FIXED_AMOUNT_PROMO / FREE_COMBO_PROMO + PROMOTION_COMBO)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_calc_promotion_max_discount(
    p_promotion_id UUID,
    p_gross_total NUMERIC,
    p_combo_total NUMERIC DEFAULT 0
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_discount_type public.promotion_discount_type_enum;
    v_pct NUMERIC(5,2);
    v_max_disc NUMERIC(12,2);
    v_fixed_disc NUMERIC(12,2);
    v_free_qty INT;
    v_eligible_combo_price NUMERIC(12,2);
    v_cap NUMERIC(12,2) := 0;
BEGIN
    SELECT discount_type INTO v_discount_type
    FROM public.promotion
    WHERE id = p_promotion_id AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    IF v_discount_type = 'percentage' THEN
        SELECT percentage, max_discount
        INTO v_pct, v_max_disc
        FROM public.percentage_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong PERCENTAGE_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        v_cap := ROUND(GREATEST(0, COALESCE(p_gross_total, 0)) * (v_pct / 100.0), 2);
        IF v_max_disc IS NOT NULL AND v_cap > v_max_disc THEN
            v_cap := v_max_disc;
        END IF;
    ELSIF v_discount_type = 'fixed_amount' THEN
        SELECT fixed_discount INTO v_fixed_disc
        FROM public.fixed_amount_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong FIXED_AMOUNT_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        v_cap := LEAST(GREATEST(0, COALESCE(p_gross_total, 0)), v_fixed_disc);
    ELSIF v_discount_type = 'free_combo' THEN
        SELECT free_quantity INTO v_free_qty
        FROM public.free_combo_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong FREE_COMBO_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        SELECT COALESCE(MAX(c.unit_price), 0) INTO v_eligible_combo_price
        FROM public.promotion_combo pc
        JOIN public.combo c ON c.id = pc.combo_id
        WHERE pc.promotion_id = p_promotion_id
          AND c.deleted_at IS NULL
          AND c.status = 'active';

        -- Chỉ giảm tối đa trên phần tiền combo thực tế của đơn (không giảm lấn sang tiền vé)
        v_cap := LEAST(GREATEST(0, COALESCE(p_combo_total, 0)), v_free_qty * v_eligible_combo_price);
    END IF;

    RETURN COALESCE(v_cap, 0);
END;
$$;


-- =============================================================================
-- HÀM NỘI BỘ KIỂM TRA ĐIỀU KIỆN ÁP DỤNG KHUYẾN MÃI (PROMOTION_CONDITION)
-- Trả về NULL nếu đơn đủ điều kiện, ngược lại trả về lý do (tiếng Việt).
--   p_ticket_count    : số vé của đơn; NULL = bỏ qua điều kiện số vé
--   p_payment_methods : phương thức của các payment 'success'; NULL = chưa thanh toán, bỏ qua
--   p_booking_id      : đơn đang xét, được loại trừ khi đếm các đơn khác của khách
--   p_booking_time    : thời điểm đặt của đơn (xác định "trong ngày", giờ Việt Nam)
-- Dùng bởi sp_insert_booking, sp_update_booking (gắn mã & xác nhận thanh toán)
-- và GET /promotions/available (hiển thị lý do chưa đủ điều kiện).
-- =============================================================================
-- Tên hiển thị của phương thức thanh toán (dùng trong thông báo lỗi khuyến mãi)
CREATE OR REPLACE FUNCTION public.fn_payment_method_label(p_method TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE p_method
        WHEN 'momo'         THEN 'Ví MoMo'
        WHEN 'zalopay'      THEN 'ZaloPay'
        WHEN 'vnpay'        THEN 'VNPAY'
        WHEN 'shopeepay'    THEN 'ShopeePay'
        WHEN 'credit_card'  THEN 'thẻ tín dụng'
        WHEN 'banking'      THEN 'chuyển khoản'
        WHEN 'cash'         THEN 'tiền mặt'
        WHEN 'cgv_giftcard' THEN 'thẻ quà tặng CGV'
        WHEN 'cgv_point'    THEN 'điểm CGV'
        ELSE p_method
    END;
$$;

CREATE OR REPLACE FUNCTION public.fn_promotion_condition_violation(
    p_promotion_id    UUID,
    p_user_id         UUID,
    p_showtime_id     UUID,
    p_ticket_count    INT DEFAULT NULL,
    p_payment_methods TEXT[] DEFAULT NULL,
    p_booking_id      UUID DEFAULT NULL,
    p_booking_time    TIMESTAMPTZ DEFAULT now()
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    c              public.promotion_condition%ROWTYPE;
    v_tier         public.membership_tier_enum;
    v_tier_expiry  DATE;
    v_start        TIMESTAMPTZ;
    v_local_start  TIMESTAMP;
    v_room_type    public.room_room_type_enum;
    v_weekday      INT;
    v_start_clock  TIME;
    v_in_window    BOOLEAN;
    v_bad_methods  TEXT[];
    v_today        DATE := (COALESCE(p_booking_time, now()) AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE;
BEGIN
    SELECT * INTO c FROM public.promotion_condition WHERE promotion_id = p_promotion_id;
    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    -- 1. Hạng hội viên (hạng hết hạn được tính như 'standard')
    IF c.min_tier IS NOT NULL THEN
        SELECT tier, tier_expiry_date INTO v_tier, v_tier_expiry
        FROM public.membership
        WHERE user_id = p_user_id AND deleted_at IS NULL AND is_active IS TRUE;

        IF NOT FOUND THEN
            RETURN format('Chỉ dành cho hội viên hạng %s trở lên: khách chưa có thẻ thành viên hoặc thẻ đang bị khóa.',
                          upper(c.min_tier::TEXT));
        END IF;
        IF v_tier_expiry IS NOT NULL AND v_tier_expiry < v_today THEN
            v_tier := 'standard';
        END IF;
        IF v_tier < c.min_tier THEN
            RETURN format('Chỉ dành cho hội viên hạng %s trở lên (hạng hiện tại: %s).',
                          upper(c.min_tier::TEXT), upper(v_tier::TEXT));
        END IF;
    END IF;

    -- 2. Khách mới: chưa có đơn nào đã thanh toán / hoàn tiền / đang giữ chỗ còn hạn
    IF c.new_customer_only AND EXISTS (
        SELECT 1 FROM public.booking b
        WHERE b.user_id = p_user_id
          AND b.id IS DISTINCT FROM p_booking_id
          AND b.deleted_at IS NULL
          AND (b.status IN ('confirmed', 'refunded')
               OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now())))
    ) THEN
        RETURN 'Chỉ dành cho khách hàng mới chưa từng đặt vé.';
    END IF;

    -- 3. Đơn đầu tiên trong ngày
    IF c.first_booking_of_day AND EXISTS (
        SELECT 1 FROM public.booking b
        WHERE b.user_id = p_user_id
          AND b.id IS DISTINCT FROM p_booking_id
          AND b.deleted_at IS NULL
          AND (b.booking_time AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE = v_today
          AND (b.status IN ('confirmed', 'refunded')
               OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now())))
    ) THEN
        RETURN 'Chỉ áp dụng cho đơn đầu tiên trong ngày của khách hàng.';
    END IF;

    -- 4. Số vé tối thiểu
    IF c.min_tickets IS NOT NULL AND p_ticket_count IS NOT NULL AND p_ticket_count < c.min_tickets THEN
        RETURN format('Cần tối thiểu %s vé trong đơn (đơn hiện có %s vé).', c.min_tickets, p_ticket_count);
    END IF;

    -- 5. Điều kiện về suất chiếu: thứ trong tuần, khung giờ, loại phòng
    IF c.showtime_weekdays IS NOT NULL OR c.showtime_from IS NOT NULL OR c.room_types IS NOT NULL THEN
        SELECT st.start_time, r.room_type INTO v_start, v_room_type
        FROM public.showtime st
        JOIN public.room r ON r.id = st.room_id
        WHERE st.id = p_showtime_id;

        IF NOT FOUND THEN
            RETURN 'Không xác định được suất chiếu của đơn để kiểm tra điều kiện khuyến mãi.';
        END IF;

        v_local_start := v_start AT TIME ZONE 'Asia/Ho_Chi_Minh';
        v_weekday := EXTRACT(ISODOW FROM v_local_start)::INT;
        v_start_clock := v_local_start::TIME;

        IF c.showtime_weekdays IS NOT NULL AND NOT (v_weekday = ANY (c.showtime_weekdays)) THEN
            RETURN format('Chỉ áp dụng cho suất chiếu vào %s.', (
                SELECT string_agg(CASE d WHEN 7 THEN 'Chủ nhật' ELSE 'Thứ ' || (d + 1) END, ', ' ORDER BY d)
                FROM unnest(c.showtime_weekdays) AS d
            ));
        END IF;

        IF c.showtime_from IS NOT NULL THEN
            v_in_window := CASE
                WHEN c.showtime_from < c.showtime_to
                    THEN v_start_clock >= c.showtime_from AND v_start_clock < c.showtime_to
                ELSE v_start_clock >= c.showtime_from OR v_start_clock < c.showtime_to
            END;
            IF NOT v_in_window THEN
                RETURN format('Chỉ áp dụng cho suất chiếu bắt đầu từ %s đến trước %s (suất này bắt đầu lúc %s).',
                              to_char(c.showtime_from, 'HH24:MI'), to_char(c.showtime_to, 'HH24:MI'),
                              to_char(v_start_clock, 'HH24:MI'));
            END IF;
        END IF;

        IF c.room_types IS NOT NULL AND (v_room_type IS NULL OR NOT (v_room_type = ANY (c.room_types))) THEN
            RETURN format('Chỉ áp dụng cho phòng chiếu %s.', (
                SELECT string_agg(upper(t::TEXT), ', ') FROM unnest(c.room_types) AS t
            ));
        END IF;
    END IF;

    -- 6. Phương thức thanh toán
    IF c.payment_methods IS NOT NULL AND p_payment_methods IS NOT NULL THEN
        SELECT array_agg(DISTINCT m ORDER BY m) INTO v_bad_methods
        FROM unnest(p_payment_methods) AS m
        WHERE NOT (m = ANY (c.payment_methods::TEXT[]));

        IF v_bad_methods IS NOT NULL THEN
            RETURN format('Chỉ áp dụng khi thanh toán bằng %s (đơn đang thanh toán bằng %s).',
                          (SELECT string_agg(public.fn_payment_method_label(m), ', ')
                           FROM unnest(c.payment_methods::TEXT[]) AS m),
                          (SELECT string_agg(public.fn_payment_method_label(m), ', ')
                           FROM unnest(v_bad_methods) AS m));
        END IF;
    END IF;

    RETURN NULL;
END;
$$;


-- =============================================================================
-- MỤC 2.1 (1.0 ĐIỂM): STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG BOOKING
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 2.1.1 THỦ TỤC THÊM MỚI ĐƠN ĐẶT VÉ (sp_insert_booking)
-- Kiểm tra đầy đủ ràng buộc bảng & nghiệp vụ với thông báo lỗi cụ thể:
--   - Mã đặt vé (>= 3 ký tự) và duy nhất trên các đơn active
--   - User tồn tại & đang is_active
--   - Tiền vé/combo/giảm giá/điểm >= 0
--   - Suất chiếu (showtime.deleted_at IS NULL, chưa cancelled/ended, start_time >= now())
--   - Phim (movie.deleted_at IS NULL): kiểm duyệt độ tuổi (C13/C16/C18 -> từ chối
--     cả trường hợp dob bị NULL hoặc chưa đủ tuổi)
--   - Hội viên: kiểm tra thẻ active, số dư cgv_points & ghi point_transaction ('redeem')
--   - Khuyến mãi: kiểm tra status='active', hiệu lực, usage_limit, per_user_limit,
--     min_order_value, trần theo PERCENTAGE/FIXED_AMOUNT/FREE_COMBO & tăng used_count
--   - Chọn ghế trực tiếp (p_seat_ids): nếu truyền danh sách ghế, tự tính ticket_total
--     theo showtime.base_price + seat_type.surcharge, tạo booking_detail tương ứng
--     và kích hoạt các trigger chống trùng ghế & không hở 1 ghế lẻ
-- -----------------------------------------------------------------------------
-- Xóa signature cũ (10 tham số) trước khi tạo bản mới có p_seat_ids để tránh overload mơ hồ
DROP PROCEDURE IF EXISTS public.sp_insert_booking(
    VARCHAR, UUID, UUID, NUMERIC, NUMERIC, NUMERIC, UUID, INT, UUID, UUID
);

CREATE OR REPLACE PROCEDURE public.sp_insert_booking(
    p_booking_code VARCHAR(50),
    p_user_id UUID,
    p_showtime_id UUID,
    p_ticket_total NUMERIC DEFAULT 0,
    p_combo_total NUMERIC DEFAULT 0,
    p_discount_amount NUMERIC DEFAULT 0,
    p_promotion_id UUID DEFAULT NULL,
    p_points_used INT DEFAULT 0,
    p_invoice_receiver_id UUID DEFAULT NULL,
    p_seat_ids UUID[] DEFAULT NULL,
    INOUT p_new_booking_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_active BOOLEAN;
    v_user_name VARCHAR(100);
    v_user_dob DATE;
    v_user_age INT;
    v_membership_id UUID;
    v_user_points INT := 0;
    v_membership_active BOOLEAN := FALSE;
    v_showtime_status VARCHAR(30);
    v_showtime_start TIMESTAMPTZ;
    v_showtime_room_id UUID;
    v_showtime_base_price NUMERIC(12,2);
    v_movie_title VARCHAR(255);
    v_movie_rated VARCHAR(20);
    v_required_age INT := 0;
    v_has_seats BOOLEAN := FALSE;
    v_seat_count INT := 0;
    v_distinct_seat_count INT := 0;
    v_seat_id UUID;
    v_seat_info RECORD;
    v_effective_ticket_total NUMERIC(12,2) := 0;
    v_ticket_no INT := 0;
    v_seat_label VARCHAR(50);
    v_seat_price NUMERIC(12,2);
    v_promo_status public.promotion_status_enum;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC(12,2);
    v_promo_usage_limit INT;
    v_promo_used_count INT;
    v_promo_per_user_limit INT;
    v_user_promo_uses INT := 0;
    v_gross_total NUMERIC(12,2);
    v_effective_discount NUMERIC(12,2) := 0;
    v_max_allowed_discount NUMERIC(12,2);
    v_calculated_final NUMERIC(12,2);
    v_now TIMESTAMPTZ := now();
    v_receiver_exists BOOLEAN := FALSE;
    v_condition_error TEXT;
BEGIN
    v_has_seats := (p_seat_ids IS NOT NULL AND COALESCE(array_length(p_seat_ids, 1), 0) > 0);

    -- 1. Validate mã đặt vé
    IF p_booking_code IS NULL OR length(trim(p_booking_code)) < 3 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã đặt vé không được để trống và phải có ít nhất 3 ký tự!';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.booking
        WHERE booking_code = trim(p_booking_code) AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Lỗi trùng lặp: Mã đặt vé "%" đã tồn tại trong hệ thống, vui lòng chọn mã khác!', trim(p_booking_code);
    END IF;

    -- 2. Validate Khách hàng (User)
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID khách hàng (p_user_id) không được để trống!';
    END IF;

    SELECT is_active, name, dob INTO v_user_active, v_user_name, v_user_dob
    FROM public.users
    WHERE id = p_user_id AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Khách hàng với ID "%" không tồn tại hoặc đã bị xóa!', p_user_id;
    END IF;

    IF v_user_active IS NOT TRUE THEN
        RAISE EXCEPTION 'Tài khoản bị khóa: Khách hàng "%" (ID: %) hiện đang bị vô hiệu hóa, không thể tạo đơn đặt vé!', v_user_name, p_user_id;
    END IF;

    -- 3. Validate các khoản tiền & điểm sử dụng
    IF NOT v_has_seats AND (p_ticket_total IS NULL OR p_ticket_total < 0) THEN
        RAISE EXCEPTION 'Lỗi số tiền: Tổng tiền vé không được nhỏ hơn 0 (Giá trị nhập: %)!', p_ticket_total;
    END IF;

    IF v_has_seats AND p_ticket_total IS NOT NULL AND p_ticket_total < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Tổng tiền vé không được nhỏ hơn 0 (Giá trị nhập: %)!', p_ticket_total;
    END IF;

    IF COALESCE(p_combo_total, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Tổng tiền combo bắp nước không được âm (Giá trị nhập: %)!', p_combo_total;
    END IF;

    IF v_has_seats AND COALESCE(p_combo_total, 0) > 0 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Khi chọn ghế trực tiếp (p_seat_ids), vui lòng để combo_total = 0 và thêm combo sau qua API /bookings/:id/combos để đảm bảo đồng bộ trigger tổng tiền!';
    END IF;

    IF COALESCE(p_discount_amount, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Số tiền giảm giá không được âm (Giá trị nhập: %)!', p_discount_amount;
    END IF;

    IF COALESCE(p_points_used, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi điểm thưởng: Số điểm sử dụng không được âm (Giá trị nhập: %)!', p_points_used;
    END IF;

    -- 4. Validate Người nhận hóa đơn nếu có truyền p_invoice_receiver_id
    IF p_invoice_receiver_id IS NOT NULL AND to_regclass('public.invoice_receiver') IS NOT NULL THEN
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.invoice_receiver WHERE receiver_id = $1 AND deleted_at IS NULL)'
        INTO v_receiver_exists USING p_invoice_receiver_id;

        IF NOT v_receiver_exists THEN
            RAISE EXCEPTION 'Không tìm thấy: Thông tin người nhận hóa đơn ID "%" không tồn tại!', p_invoice_receiver_id;
        END IF;

        -- Thông tin xuất hoá đơn phải là của chính khách đặt vé
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.invoice_receiver WHERE receiver_id = $1 AND user_id = $2)'
        INTO v_receiver_exists USING p_invoice_receiver_id, p_user_id;

        IF NOT v_receiver_exists THEN
            RAISE EXCEPTION 'Lỗi hoá đơn: Thông tin xuất hoá đơn ID "%" thuộc về khách hàng khác, không dùng được cho đơn này!', p_invoice_receiver_id;
        END IF;
    END IF;

    -- 5. Validate Suất chiếu & Phim (lọc deleted_at IS NULL ở cả showtime và movie)
    IF p_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID suất chiếu (p_showtime_id) không được để trống!';
    END IF;

    SELECT st.status::TEXT, st.start_time, st.room_id, st.base_price,
           m.title::TEXT,
           upper(trim(m.age_rating))
    INTO v_showtime_status, v_showtime_start, v_showtime_room_id, v_showtime_base_price,
         v_movie_title, v_movie_rated
    FROM public.showtime st
    JOIN public.movie m ON st.movie_id = m.id
    WHERE st.id = p_showtime_id
      AND st.deleted_at IS NULL
      AND m.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Suất chiếu ID "%" hoặc phim tương ứng không tồn tại / đã bị xóa!', p_showtime_id;
    END IF;

    IF v_showtime_status IN ('cancelled', 'ended') THEN
        RAISE EXCEPTION 'Suất chiếu không khả dụng: Suất chiếu "%" đã kết thúc hoặc bị hủy (trạng thái: %)!', p_showtime_id, v_showtime_status;
    END IF;

    IF v_showtime_start < v_now THEN
        RAISE EXCEPTION 'Lỗi thời gian: Không thể đặt vé cho suất chiếu đã diễn ra trong quá khứ (Thời gian chiếu: %)!', v_showtime_start;
    END IF;

    -- Kiểm duyệt độ tuổi bắt buộc theo nhãn phim (không cho phép dob NULL lọt qua với phim C13/C16/C18)
    v_required_age := CASE
        WHEN v_movie_rated IN ('C18', 'T18') THEN 18
        WHEN v_movie_rated IN ('C16', 'T16') THEN 16
        WHEN v_movie_rated IN ('C13', 'T13') THEN 13
        ELSE 0
    END;

    IF v_required_age > 0 THEN
        IF v_user_dob IS NULL THEN
            RAISE EXCEPTION 'VI PHẠM ĐỘ TUỔI: Phim "%" gắn nhãn % yêu cầu từ % tuổi trở lên, khách hàng "%" chưa khai báo ngày sinh (dob)!',
                v_movie_title, v_movie_rated, v_required_age, v_user_name;
        END IF;

        v_user_age := EXTRACT(YEAR FROM age(CURRENT_DATE, v_user_dob))::INT;
        IF v_user_age < v_required_age THEN
            RAISE EXCEPTION 'VI PHẠM ĐỘ TUỔI: Phim "%" gắn nhãn % yêu cầu khán giả từ % tuổi trở lên (Khách hàng "%" hiện % tuổi)!',
                v_movie_title, v_movie_rated, v_required_age, v_user_name, v_user_age;
        END IF;
    END IF;

    -- 5b. Nếu có truyền danh sách ghế p_seat_ids: kiểm tra từng ghế & tự tính ticket_total từ showtime.base_price + seat_type.surcharge
    IF v_has_seats THEN
        IF EXISTS (SELECT 1 FROM unnest(p_seat_ids) AS s(id) WHERE s.id IS NULL) THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Danh sách ghế (p_seat_ids) không được chứa giá trị NULL!';
        END IF;

        SELECT COUNT(*), COUNT(DISTINCT s.id)
        INTO v_seat_count, v_distinct_seat_count
        FROM unnest(p_seat_ids) AS s(id);

        IF v_seat_count <> v_distinct_seat_count THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Danh sách ghế đặt bị trùng lặp mã ghế!';
        END IF;

        v_effective_ticket_total := 0;
        FOR v_seat_id IN
            SELECT s.id
            FROM unnest(p_seat_ids) WITH ORDINALITY AS s(id, ord)
            ORDER BY s.ord
        LOOP
            SELECT s.room_id, s."row", s.col,
                   COALESCE(st_type.surcharge, 0) AS surcharge
            INTO v_seat_info
            FROM public.seat s
            JOIN public.room r ON r.id = s.room_id
            JOIN public.cinema c ON c.id = r.cinema_id
            JOIN public.seat_type st_type ON st_type.id = s.seat_type_id
            WHERE s.id = v_seat_id
              AND s.deleted_at IS NULL
              AND r.deleted_at IS NULL
              AND c.deleted_at IS NULL
              AND c.is_active = TRUE
              AND st_type.deleted_at IS NULL
              AND st_type.is_active = TRUE;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Không tìm thấy: Ghế (seat_id=%) không tồn tại hoặc phòng/rạp/hạng ghế đang ngưng hoạt động!', v_seat_id;
            END IF;

            IF v_seat_info.room_id <> v_showtime_room_id THEN
                RAISE EXCEPTION 'SAI PHÒNG CHIẾU: Ghế %-% (room_id=%) không thuộc phòng chiếu của suất chiếu "%" (room_id=%)!',
                    v_seat_info."row", v_seat_info.col, v_seat_info.room_id, p_showtime_id, v_showtime_room_id;
            END IF;

            v_effective_ticket_total := v_effective_ticket_total + (v_showtime_base_price + v_seat_info.surcharge)::NUMERIC(12,2);
        END LOOP;
    ELSE
        v_effective_ticket_total := COALESCE(p_ticket_total, 0);
    END IF;

    v_gross_total := v_effective_ticket_total + COALESCE(p_combo_total, 0);

    -- 6. Validate điểm thưởng & trừ điểm sang POINT_TRANSACTION (Module 1 sql/user)
    IF COALESCE(p_points_used, 0) > 0 THEN
        SELECT id, COALESCE(cgv_points, 0), is_active
        INTO v_membership_id, v_user_points, v_membership_active
        FROM public.membership
        WHERE user_id = p_user_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi hội viên: Khách hàng "%" chưa có thẻ thành viên để sử dụng CGV Points!', v_user_name;
        END IF;

        IF v_membership_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Lỗi hội viên: Thẻ thành viên của khách hàng "%" hiện đang bị khóa!', v_user_name;
        END IF;

        IF p_points_used > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng "%" chỉ có % điểm, không thể sử dụng % điểm!',
                v_user_name, v_user_points, p_points_used;
        END IF;
    END IF;

    -- 7. Validate Mã khuyến mãi & Tính trần giảm giá theo phân lớp EERD
    IF p_promotion_id IS NOT NULL THEN
        SELECT status, start_time, end_time, min_order_value,
               usage_limit, used_count, per_user_limit
        INTO v_promo_status, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_usage_limit, v_promo_used_count, v_promo_per_user_limit
        FROM public.promotion
        WHERE id = p_promotion_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi với ID "%" không tồn tại!', p_promotion_id;
        END IF;

        IF v_promo_status <> 'active'::public.promotion_status_enum THEN
            RAISE EXCEPTION 'Khuyến mãi không hợp lệ: Chương trình khuyến mãi đang ở trạng thái "%"!', v_promo_status;
        END IF;

        IF v_now < v_promo_start OR v_now > v_promo_end THEN
            RAISE EXCEPTION 'Hết hiệu lực: Mã khuyến mãi chỉ áp dụng từ % đến %!', v_promo_start, v_promo_end;
        END IF;

        IF v_promo_usage_limit IS NOT NULL AND v_promo_used_count >= v_promo_usage_limit THEN
            RAISE EXCEPTION 'Hết lượt sử dụng: Chương trình khuyến mãi đã đạt giới hạn %/% lượt!', v_promo_used_count, v_promo_usage_limit;
        END IF;

        IF v_promo_per_user_limit IS NOT NULL THEN
            SELECT COUNT(*) INTO v_user_promo_uses
            FROM public.booking
            WHERE user_id = p_user_id
              AND promotion_id = p_promotion_id
              AND status IN ('pending', 'confirmed')
              AND deleted_at IS NULL;

            IF v_user_promo_uses >= v_promo_per_user_limit THEN
                RAISE EXCEPTION 'Vượt giới hạn cá nhân: Khách hàng "%" đã sử dụng mã khuyến mãi này %/% lần cho phép!',
                    v_user_name, v_user_promo_uses, v_promo_per_user_limit;
            END IF;
        END IF;

        v_condition_error := public.fn_promotion_condition_violation(
            p_promotion_id, p_user_id, p_showtime_id,
            CASE WHEN v_has_seats THEN v_seat_count ELSE NULL END,
            NULL, NULL, v_now
        );
        IF v_condition_error IS NOT NULL THEN
            RAISE EXCEPTION 'Không đủ điều kiện khuyến mãi: %', v_condition_error;
        END IF;

        IF v_gross_total < COALESCE(v_promo_min_order, 0) THEN
            RAISE EXCEPTION 'Chưa đạt đơn tối thiểu: Tổng đơn (% VNĐ) chưa đạt mức tối thiểu % VNĐ để áp dụng khuyến mãi!',
                v_gross_total, v_promo_min_order;
        END IF;

        v_max_allowed_discount := public.fn_calc_promotion_max_discount(
            p_promotion_id, v_gross_total, COALESCE(p_combo_total, 0)
        );

        IF COALESCE(p_discount_amount, 0) = 0 THEN
            v_effective_discount := v_max_allowed_discount;
        ELSIF p_discount_amount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm nhập (% VNĐ) vượt quá mức tối đa cho phép (% VNĐ)!',
                p_discount_amount, v_max_allowed_discount;
        ELSE
            v_effective_discount := p_discount_amount;
        END IF;

        UPDATE public.promotion
        SET used_count = used_count + 1,
            updated_at = v_now
        WHERE id = p_promotion_id;
    ELSE
        IF COALESCE(p_discount_amount, 0) > 0 THEN
            RAISE EXCEPTION 'Lỗi chiết khấu: Không thể nhập số tiền giảm giá (% VNĐ) khi không áp dụng mã khuyến mãi!',
                p_discount_amount;
        END IF;
        v_effective_discount := 0;
    END IF;

    -- 8. Tính toán final_amount an toàn & sinh UUID mới luôn tươi
    v_calculated_final := GREATEST(
        0,
        v_gross_total - v_effective_discount - (COALESCE(p_points_used, 0) * 1000)
    );

    p_new_booking_id := public.uuid_generate_v4();

    INSERT INTO public.booking (
        id, booking_code, booking_time, created_at, updated_at,
        user_id, showtime_id, invoice_receiver_id,
        ticket_total, combo_total, discount_amount, final_amount,
        promotion_id, status, expire_at, points_earned, points_used
    ) VALUES (
        p_new_booking_id,
        trim(p_booking_code),
        v_now,
        v_now,
        v_now,
        p_user_id,
        p_showtime_id,
        p_invoice_receiver_id,
        v_effective_ticket_total,
        COALESCE(p_combo_total, 0),
        v_effective_discount,
        v_calculated_final,
        p_promotion_id,
        'pending'::public.booking_status_enum,
        v_now + INTERVAL '15 minutes',
        FLOOR(v_calculated_final * 0.05 / 1000),
        COALESCE(p_points_used, 0)
    );

    -- 9. Tạo BOOKING_DETAIL tương ứng nếu có truyền danh sách ghế p_seat_ids
    --    (Kích hoạt trực tiếp trigger chống trùng ghế, không hở 1 ghế lẻ & dẫn xuất)
    IF v_has_seats THEN
        v_ticket_no := 0;
        FOR v_seat_id IN
            SELECT s.id
            FROM unnest(p_seat_ids) WITH ORDINALITY AS s(id, ord)
            ORDER BY s.ord
        LOOP
            v_ticket_no := v_ticket_no + 1;

            SELECT s."row", s.col, st_type.code::TEXT AS seat_type,
                   COALESCE(st_type.surcharge, 0) AS surcharge
            INTO v_seat_info
            FROM public.seat s
            JOIN public.seat_type st_type ON st_type.id = s.seat_type_id
            WHERE s.id = v_seat_id;

            v_seat_label := v_seat_info."row" || v_seat_info.col;
            v_seat_price := (v_showtime_base_price + v_seat_info.surcharge)::NUMERIC(12,2);

            INSERT INTO public.booking_detail (
                booking_id, ticket_no, seat_id, seat_label, seat_type, price, status, qrcode
            ) VALUES (
                p_new_booking_id,
                v_ticket_no,
                v_seat_id,
                v_seat_label,
                v_seat_info.seat_type,
                v_seat_price,
                'active'::public.booking_detail_status_enum,
                'QR-' || trim(p_booking_code) || '-' || v_ticket_no
            );
        END LOOP;
    END IF;

    -- 10. Ghi giao dịch đổi điểm vào point_transaction nếu có dùng điểm (kích hoạt trigger Module 1)
    IF COALESCE(p_points_used, 0) > 0 AND to_regclass('public.point_transaction') IS NOT NULL THEN
        INSERT INTO public.point_transaction (
            id, membership_id, type, points, balance_after, reference_id, created_at
        ) VALUES (
            public.uuid_generate_v4(), v_membership_id, 'redeem', p_points_used, 0,
            p_new_booking_id::TEXT, clock_timestamp()
        );
    END IF;

    RAISE NOTICE '>>> Thêm mới đơn đặt vé "%" thành công (ID: %, Số ghế: %, Phải trả: % VNĐ)',
        trim(p_booking_code), p_new_booking_id, v_seat_count, v_calculated_final;
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.2 THỦ TỤC CẬP NHẬT ĐƠN ĐẶT VÉ (sp_update_booking)
-- Sửa triệt để toàn bộ lỗ hổng từ FEEDBACK.md:
--   - Chống xung đột tham số p_clear_promotion = TRUE + p_promotion_id IS NOT NULL
--   - State Machine chặt chẽ (chặn pending -> refunded, cancelled <-> expired)
--   - Kiểm tra quá hạn expire_at và kiểm tra thanh toán đủ trước khi confirmed
--   - Giải phóng ghế (booking_detail.status = 'cancelled'), trả lượt promotion
--     và hoàn điểm khi chuyển pending -> cancelled/expired
--   - Fix bẫy SELECT INTO -> NULL khi đọc điểm từ public.membership
--   - Kiểm tra đầy đủ usage_limit & per_user_limit khi gắn/đổi khuyến mãi
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_update_booking(
    p_booking_id UUID,
    p_status VARCHAR(20) DEFAULT NULL,
    p_promotion_id UUID DEFAULT NULL,
    p_clear_promotion BOOLEAN DEFAULT FALSE,
    p_discount_amount NUMERIC DEFAULT NULL,
    p_points_used INT DEFAULT NULL,
    p_expire_at TIMESTAMPTZ DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_target_status public.booking_status_enum;
    v_target_promo_id UUID;
    v_target_discount NUMERIC(12,2);
    v_target_points_used INT;
    v_target_expire_at TIMESTAMPTZ;
    v_gross_total NUMERIC(12,2);
    v_promo_status public.promotion_status_enum;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC(12,2);
    v_promo_usage_limit INT;
    v_promo_used_count INT;
    v_promo_per_user_limit INT;
    v_user_promo_uses INT := 0;
    v_max_allowed_discount NUMERIC(12,2);
    v_membership_id UUID;
    v_user_points INT := 0;
    v_membership_active BOOLEAN := FALSE;
    v_points_delta INT := 0;
    v_paid_sum NUMERIC(14,2) := 0;
    v_new_final NUMERIC(12,2);
    v_new_points_earned INT;
    v_earned_to_revoke INT := 0;
    v_ticket_count INT := 0;
    v_paid_methods TEXT[];
    v_condition_error TEXT;
    v_now TIMESTAMPTZ := now();
BEGIN
    IF p_clear_promotion IS TRUE AND p_promotion_id IS NOT NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Không thể đồng thời truyền p_clear_promotion = TRUE và p_promotion_id!';
    END IF;

    SELECT * INTO v_booking
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa!', p_booking_id;
    END IF;

    -- 1. Kiểm soát State Machine chuyển đổi trạng thái
    IF p_status IS NOT NULL AND length(trim(p_status)) > 0 THEN
        BEGIN
            v_target_status := lower(trim(p_status))::public.booking_status_enum;
        EXCEPTION WHEN OTHERS THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái mới "%" không hợp lệ (chấp nhận: pending, confirmed, cancelled, expired, refunded)!', p_status;
        END;

        IF v_booking.status <> v_target_status THEN
            IF v_booking.status IN ('confirmed', 'cancelled', 'expired', 'refunded') AND v_target_status = 'pending' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Không thể đưa đơn vé đã kết thúc ("%") quay lại "pending"!', v_booking.status;
            END IF;

            IF v_booking.status = 'pending' AND v_target_status = 'refunded' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang chờ thanh toán ("pending"), chưa thanh toán nên không thể chuyển sang "refunded"!', v_booking.booking_code;
            END IF;

            IF v_booking.status IN ('cancelled', 'expired') THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang ở trạng thái cuối ("%") nên không thể chuyển sang "%"! ',
                    v_booking.booking_code, v_booking.status, v_target_status;
            END IF;

            IF v_booking.status = 'confirmed' AND v_target_status IN ('cancelled', 'expired') THEN
                RAISE EXCEPTION 'Chính sách không hoàn hủy: Đơn vé "%" đã xác nhận thanh toán ("confirmed"), chỉ có thể chuyển sang "refunded" nếu hoàn tiền!', v_booking.booking_code;
            END IF;

            IF v_booking.status = 'refunded' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đã hoàn tiền ("refunded"), không thể thay đổi trạng thái sang "%"!', v_booking.booking_code, v_target_status;
            END IF;
        END IF;
    ELSE
        v_target_status := v_booking.status;
    END IF;

    -- 2. Chặn chỉnh sửa thông tin khuyến mãi / điểm / hạn giữ chỗ nếu đơn không ở trạng thái pending
    IF (p_promotion_id IS NOT NULL OR p_clear_promotion IS TRUE OR p_discount_amount IS NOT NULL
        OR p_points_used IS NOT NULL OR p_expire_at IS NOT NULL)
       AND v_booking.status <> 'pending' THEN
        RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang ở trạng thái "%", chỉ cho phép chỉnh sửa chi tiết tài chính khi đơn đang "pending"!',
            v_booking.booking_code, v_booking.status;
    END IF;

    v_gross_total := v_booking.ticket_total + v_booking.combo_total;

    IF p_clear_promotion IS TRUE THEN
        v_target_promo_id := NULL;
        v_target_discount := 0;
    ELSE
        v_target_promo_id := COALESCE(p_promotion_id, v_booking.promotion_id);
        v_target_discount := COALESCE(p_discount_amount, v_booking.discount_amount);
    END IF;

    IF v_target_discount < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Số tiền giảm giá không được âm (Giá trị: %)!', v_target_discount;
    END IF;

    -- 3. Validate khuyến mãi đầy đủ (kể cả usage_limit & per_user_limit khi gắn/đổi mã)
    IF v_target_promo_id IS NOT NULL THEN
        SELECT status, start_time, end_time, min_order_value,
               usage_limit, used_count, per_user_limit
        INTO v_promo_status, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_usage_limit, v_promo_used_count, v_promo_per_user_limit
        FROM public.promotion
        WHERE id = v_target_promo_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi ID "%" không tồn tại!', v_target_promo_id;
        END IF;

        IF p_promotion_id IS NOT NULL THEN
            IF v_promo_status <> 'active'::public.promotion_status_enum THEN
                RAISE EXCEPTION 'Lỗi chiết khấu: Chương trình khuyến mãi đang ở trạng thái "%"!', v_promo_status;
            END IF;
            IF v_now < v_promo_start OR v_now > v_promo_end THEN
                RAISE EXCEPTION 'Lỗi chiết khấu: Mã khuyến mãi chỉ áp dụng từ % đến %!', v_promo_start, v_promo_end;
            END IF;
            IF v_target_promo_id IS DISTINCT FROM v_booking.promotion_id THEN
                IF v_promo_usage_limit IS NOT NULL AND v_promo_used_count >= v_promo_usage_limit THEN
                    RAISE EXCEPTION 'Hết lượt sử dụng: Chương trình khuyến mãi đã đạt giới hạn %/% lượt!', v_promo_used_count, v_promo_usage_limit;
                END IF;
                IF v_promo_per_user_limit IS NOT NULL THEN
                    SELECT COUNT(*) INTO v_user_promo_uses
                    FROM public.booking
                    WHERE user_id = v_booking.user_id
                      AND promotion_id = v_target_promo_id
                      AND id <> p_booking_id
                      AND status IN ('pending', 'confirmed')
                      AND deleted_at IS NULL;

                    IF v_user_promo_uses >= v_promo_per_user_limit THEN
                        RAISE EXCEPTION 'Vượt giới hạn cá nhân: Khách hàng đã dùng mã khuyến mãi này %/% lần cho phép!',
                            v_user_promo_uses, v_promo_per_user_limit;
                    END IF;
                END IF;
            END IF;
            SELECT COUNT(*) INTO v_ticket_count
            FROM public.booking_detail
            WHERE booking_id = p_booking_id AND deleted_at IS NULL AND status <> 'cancelled';

            v_condition_error := public.fn_promotion_condition_violation(
                v_target_promo_id, v_booking.user_id, v_booking.showtime_id,
                v_ticket_count, NULL, p_booking_id, v_booking.booking_time
            );
            IF v_condition_error IS NOT NULL THEN
                RAISE EXCEPTION 'Không đủ điều kiện khuyến mãi: %', v_condition_error;
            END IF;
            IF v_gross_total < COALESCE(v_promo_min_order, 0) THEN
                RAISE EXCEPTION 'Chưa đạt đơn tối thiểu: Tổng đơn (% VNĐ) chưa đạt % VNĐ để áp dụng mã này!',
                    v_gross_total, v_promo_min_order;
            END IF;
        END IF;

        v_max_allowed_discount := public.fn_calc_promotion_max_discount(
            v_target_promo_id, v_gross_total, v_booking.combo_total
        );

        IF p_promotion_id IS NOT NULL AND p_discount_amount IS NULL THEN
            v_target_discount := v_max_allowed_discount;
        ELSIF v_target_discount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm (% VNĐ) vượt quá mức tối đa của khuyến mãi (% VNĐ)!',
                v_target_discount, v_max_allowed_discount;
        END IF;
    ELSIF v_target_discount > 0 THEN
        RAISE EXCEPTION 'Lỗi chiết khấu: Không thể áp dụng giảm giá (% VNĐ) khi đơn vé không có mã khuyến mãi!', v_target_discount;
    END IF;

    -- 4. Validate điểm thưởng (Fix bẫy SELECT INTO -> NULL bằng IF NOT FOUND + kiểm tra is_active)
    v_target_points_used := COALESCE(p_points_used, v_booking.points_used);
    IF v_target_points_used < 0 THEN
        RAISE EXCEPTION 'Lỗi điểm thưởng: Số điểm sử dụng không được âm (Giá trị: %)!', v_target_points_used;
    END IF;

    v_points_delta := v_target_points_used - v_booking.points_used;

    SELECT id, COALESCE(cgv_points, 0), is_active
    INTO v_membership_id, v_user_points, v_membership_active
    FROM public.membership
    WHERE user_id = v_booking.user_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        v_membership_id := NULL;
        v_user_points := 0;
        v_membership_active := FALSE;
    END IF;

    IF v_points_delta > 0 THEN
        IF v_membership_id IS NULL THEN
            RAISE EXCEPTION 'Lỗi hội viên: Khách hàng chưa có thẻ thành viên nên không thể sử dụng điểm thưởng!';
        END IF;
        IF v_membership_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Lỗi hội viên: Thẻ thành viên hiện đang bị khóa, không thể đổi điểm!';
        END IF;
        IF v_points_delta > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng hiện chỉ còn % điểm khả dụng, không thể dùng thêm % điểm!',
                v_user_points, v_points_delta;
        END IF;
    END IF;

    v_target_expire_at := COALESCE(p_expire_at, v_booking.expire_at);

    -- Nếu hủy hoặc hết hạn: không tính điểm tích lũy & chuẩn bị hoàn tài nguyên
    v_new_final := GREATEST(0, v_gross_total - v_target_discount - (v_target_points_used * 1000));
    v_new_points_earned := CASE
        WHEN v_target_status IN ('cancelled', 'expired', 'refunded') THEN v_booking.points_earned
        ELSE FLOOR(v_new_final * 0.05 / 1000)
    END;

    -- 5. Khi xác nhận đơn (pending -> confirmed): kiểm tra hạn expire_at & thanh toán đủ
    IF v_booking.status = 'pending' AND v_target_status = 'confirmed' THEN
        IF LEAST(v_booking.expire_at, v_target_expire_at) <= v_now THEN
            RAISE EXCEPTION 'Quá hạn giữ chỗ: Đơn vé "%" đã hết hạn giữ chỗ lúc %, không thể xác nhận thanh toán!',
                v_booking.booking_code, LEAST(v_booking.expire_at, v_target_expire_at);
        END IF;

        IF v_new_final > 0 THEN
            SELECT COALESCE(SUM(amount), 0) INTO v_paid_sum
            FROM public.payment
            WHERE booking_id = p_booking_id
              AND status = 'success'
              AND deleted_at IS NULL;

            IF v_paid_sum < v_new_final THEN
                RAISE EXCEPTION 'Lỗi thanh toán: Đơn vé "%" cần thanh toán đủ % VNĐ trước khi chuyển sang "confirmed" (hiện mới thanh toán % VNĐ)!',
                    v_booking.booking_code, v_new_final, v_paid_sum;
            END IF;
        END IF;

        -- Kiểm tra lại điều kiện khuyến mãi tại thời điểm thanh toán (kể cả phương thức thanh toán,
        -- số vé sau khi thêm/bớt ghế, hạng hội viên hiện tại)
        IF v_target_promo_id IS NOT NULL THEN
            SELECT COUNT(*) INTO v_ticket_count
            FROM public.booking_detail
            WHERE booking_id = p_booking_id AND deleted_at IS NULL AND status <> 'cancelled';

            SELECT COALESCE(array_agg(DISTINCT method::TEXT), ARRAY[]::TEXT[]) INTO v_paid_methods
            FROM public.payment
            WHERE booking_id = p_booking_id AND status = 'success' AND deleted_at IS NULL;

            v_condition_error := public.fn_promotion_condition_violation(
                v_target_promo_id, v_booking.user_id, v_booking.showtime_id,
                v_ticket_count, v_paid_methods, p_booking_id, v_booking.booking_time
            );
            IF v_condition_error IS NOT NULL THEN
                RAISE EXCEPTION 'Không đủ điều kiện khuyến mãi khi thanh toán đơn "%": %',
                    v_booking.booking_code, v_condition_error;
            END IF;
        END IF;
    END IF;

    -- 6. Cập nhật số lượt used_count cho khuyến mãi nếu có thay đổi, hủy hoặc hoàn tiền đơn
    IF (v_booking.status = 'pending' AND v_target_status IN ('cancelled', 'expired'))
       OR (v_booking.status = 'confirmed' AND v_target_status = 'refunded') THEN
        IF v_booking.promotion_id IS NOT NULL THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;
    ELSIF v_booking.status = 'pending' THEN
        IF v_booking.promotion_id IS NOT NULL AND (v_target_promo_id IS DISTINCT FROM v_booking.promotion_id) THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;
        IF v_target_promo_id IS NOT NULL AND (v_target_promo_id IS DISTINCT FROM v_booking.promotion_id) THEN
            UPDATE public.promotion
            SET used_count = used_count + 1, updated_at = v_now
            WHERE id = v_target_promo_id;
        END IF;
    END IF;

    -- 7. Cập nhật bản ghi BOOKING
    UPDATE public.booking
    SET status          = v_target_status,
        promotion_id    = v_target_promo_id,
        discount_amount = v_target_discount,
        points_used     = v_target_points_used,
        final_amount    = CASE
                              WHEN v_target_status = 'refunded' THEN v_booking.final_amount
                              ELSE v_new_final
                          END,
        points_earned   = v_new_points_earned,
        expire_at       = v_target_expire_at,
        confirmed_at    = CASE
                              WHEN v_target_status = 'confirmed' AND confirmed_at IS NULL THEN v_now
                              ELSE confirmed_at
                          END,
        updated_at      = v_now
    WHERE id = p_booking_id;

    -- 8. Giải phóng ghế nếu đơn chuyển sang cancelled / expired / refunded
    IF v_target_status IN ('cancelled', 'expired', 'refunded') AND v_booking.status <> v_target_status THEN
        UPDATE public.booking_detail
        SET status = 'cancelled'::public.booking_detail_status_enum,
            updated_at = v_now
        WHERE booking_id = p_booking_id
          AND status <> 'cancelled'::public.booking_detail_status_enum
          AND deleted_at IS NULL;
    END IF;

    -- 8b. Hoàn tiền: đánh dấu các giao dịch thanh toán thành công của đơn là 'refunded'
    --     (để fn_reconcile_daily_booking_payments đối soát đúng đơn refunded)
    IF v_booking.status = 'confirmed' AND v_target_status = 'refunded' THEN
        UPDATE public.payment
        SET status = 'refunded'::public.payment_status_enum,
            updated_at = v_now
        WHERE booking_id = p_booking_id
          AND status = 'success'::public.payment_status_enum
          AND deleted_at IS NULL;
    END IF;

    -- 9. Đồng bộ điểm sang POINT_TRANSACTION (Module 1 sql/user)
    --    Hoàn điểm đã đổi dùng type 'refund' (KHÔNG dùng 'bonus': 'bonus' được cộng vào
    --    total_points_earned và sẽ nâng hạng thẻ sai mỗi lần hủy đơn).
    --    created_at = clock_timestamp() để các giao dịch trong cùng 1 lệnh có thứ tự rõ ràng
    --    (fn_audit_user_point_history duyệt theo created_at).
    IF to_regclass('public.point_transaction') IS NOT NULL AND v_membership_id IS NOT NULL THEN
        IF v_booking.status = 'pending' AND v_target_status IN ('cancelled', 'expired') THEN
            IF v_booking.points_used > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, note, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'refund', v_booking.points_used, 0,
                        p_booking_id::TEXT, 'Hoàn điểm đã đổi do đơn ' || v_target_status, clock_timestamp());
            END IF;
        ELSIF v_booking.status = 'confirmed' AND v_target_status = 'refunded' THEN
            -- (a) Trả lại điểm khách đã dùng để giảm giá
            IF v_booking.points_used > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, note, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'refund', v_booking.points_used, 0,
                        p_booking_id::TEXT, 'Hoàn điểm đã đổi do hoàn tiền đơn', clock_timestamp());
            END IF;

            -- (b) Thu hồi điểm đã tích từ đơn này (chỉ phần đã thực sự cộng qua 'earn' của đơn,
            --     và không vượt số dư hiện có để không vi phạm chk_membership_points_non_negative)
            SELECT COALESCE(SUM(points), 0) INTO v_earned_to_revoke
            FROM public.point_transaction
            WHERE membership_id = v_membership_id
              AND type = 'earn'
              AND reference_id = p_booking_id::TEXT;

            SELECT cgv_points INTO v_user_points
            FROM public.membership
            WHERE id = v_membership_id;

            v_earned_to_revoke := LEAST(v_earned_to_revoke, COALESCE(v_user_points, 0));
            IF v_earned_to_revoke > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, note, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'adjust', -v_earned_to_revoke, 0,
                        p_booking_id::TEXT, 'Thu hồi điểm tích lũy do hoàn tiền đơn', clock_timestamp());
            END IF;
        ELSE
            IF v_points_delta > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'redeem', v_points_delta, 0,
                        p_booking_id::TEXT, clock_timestamp());
            ELSIF v_points_delta < 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'refund', ABS(v_points_delta), 0,
                        p_booking_id::TEXT, clock_timestamp());
            END IF;

            IF v_booking.status = 'pending' AND v_target_status = 'confirmed'
               AND v_membership_active IS TRUE AND v_new_points_earned > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'earn', v_new_points_earned, 0,
                        p_booking_id::TEXT, clock_timestamp());
            END IF;
        END IF;
    END IF;

    RAISE NOTICE '>>> Cập nhật đơn vé "%" thành công (Trạng thái: %, Tổng trả: % VNĐ).',
        v_booking.booking_code, v_target_status,
        CASE WHEN v_target_status = 'refunded' THEN v_booking.final_amount ELSE v_new_final END;
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.3 THỦ TỤC XÓA MỀM ĐƠN ĐẶT VÉ (sp_delete_booking - SOFT DELETE)
-- Quy định nghiệp vụ:
--   * ĐƯỢC PHÉP XÓA MỀM:
--     - Đơn 'pending', 'cancelled', 'expired' VÀ chưa có payment 'success'/'refunded'.
--     - Mục đích: Giải phóng ghế giữ chỗ tạm, hoàn trả promotion.used_count &
--       điểm đã dùng (nếu đơn đang pending), đồng thời giữ nguyên snapshot tài chính.
--   * BỊ CẤM XÓA:
--     - Đơn 'confirmed', 'refunded' hoặc đã có payment 'success'/'refunded'.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_delete_booking(
    p_booking_id UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_has_settled_payment BOOLEAN;
    v_membership_id UUID;
    v_now TIMESTAMPTZ := now();
BEGIN
    SELECT id, booking_code, status, user_id, promotion_id, points_used
    INTO v_booking
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa mềm trước đó!', p_booking_id;
    END IF;

    IF v_booking.status = 'confirmed' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT TÀI CHÍNH TỪ CHỐI: Không được phép xóa đơn vé "%" đã xác nhận thanh toán (confirmed) nhằm đảm bảo số liệu kế toán và lịch sử soát vé!', v_booking.booking_code;
    END IF;

    IF v_booking.status = 'refunded' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT KẾ TOÁN TỪ CHỐI: Không thể xóa đơn vé "%" đã hoàn tiền (refunded) vì cần lưu trữ hồ sơ đối soát!', v_booking.booking_code;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.payment
        WHERE booking_id = p_booking_id
          AND deleted_at IS NULL
          AND status IN ('success', 'refunded')
    ) INTO v_has_settled_payment;

    IF v_has_settled_payment THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT TÀI CHÍNH TỪ CHỐI: Đơn vé "%" có giao dịch thanh toán thành công/hoàn tiền liên kết trong bảng PAYMENT!', v_booking.booking_code;
    END IF;

    -- Hoàn trả lượt dùng khuyến mãi & điểm nếu xóa đơn đang pending
    IF v_booking.status = 'pending' THEN
        IF v_booking.promotion_id IS NOT NULL THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;

        IF v_booking.points_used > 0 AND to_regclass('public.point_transaction') IS NOT NULL THEN
            SELECT id INTO v_membership_id
            FROM public.membership
            WHERE user_id = v_booking.user_id AND deleted_at IS NULL;

            IF v_membership_id IS NOT NULL THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, reference_id, note, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'refund', v_booking.points_used, 0,
                        p_booking_id::TEXT, 'Hoàn điểm đã đổi do xóa đơn', clock_timestamp());
            END IF;
        END IF;
    END IF;

    UPDATE public.booking
    SET deleted_at = v_now,
        status = CASE WHEN status = 'pending' THEN 'cancelled'::public.booking_status_enum ELSE status END,
        updated_at = v_now
    WHERE id = p_booking_id;

    UPDATE public.payment
    SET deleted_at = v_now,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_combo
    SET deleted_at = v_now,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_detail
    SET deleted_at = v_now,
        status = 'cancelled'::public.booking_detail_status_enum,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    RAISE NOTICE '>>> Đã xóa mềm (Soft Delete) đơn vé "%" và giải phóng ghế (Trạng thái cũ: %).', v_booking.booking_code, v_booking.status;
END;
$$;


-- =============================================================================
-- XUẤT HOÁ ĐƠN CHO ĐƠN ĐẶT VÉ (sp_issue_booking_invoice)
-- Gắn thông tin xuất hoá đơn (INVOICE_RECEIVER) vào BOOKING.invoice_receiver_id.
-- Hai cách gọi (chọn đúng MỘT):
--   (a) p_receiver_id: dùng lại thông tin xuất hoá đơn khách đã lưu trước đó;
--   (b) p_billing_address + p_billing_email (+ p_tax_code, p_company_name, p_representative):
--       nhập thông tin mới. Có mã số thuế -> hoá đơn doanh nghiệp (tự tạo CORPORATE_CLIENT
--       nếu MST chưa có); không có -> hoá đơn cá nhân. Thông tin trùng hệt bản đã lưu thì dùng lại.
-- KHÔNG cho xuất khi:
--   * đơn không tồn tại / đã xoá;
--   * đơn chưa thanh toán xong (khác 'confirmed'): chưa phát sinh doanh thu, hoặc đã huỷ/hoàn tiền;
--   * đơn có tổng tiền 0đ (dùng điểm/khuyến mãi trả hết) -> không có gì để xuất hoá đơn;
--   * đơn đã xuất hoá đơn rồi: mỗi đơn chỉ một hoá đơn, tránh kê khai doanh thu hai lần;
--   * thông tin xuất hoá đơn chọn sẵn thuộc về khách khác, hoặc MST của doanh nghiệp đã bị xoá.
-- Trả về receiver_id đã gắn qua INOUT p_receiver_out.
-- =============================================================================
DROP PROCEDURE IF EXISTS public.sp_issue_booking_invoice(UUID, UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, UUID);
CREATE OR REPLACE PROCEDURE public.sp_issue_booking_invoice(
    p_booking_id      UUID,
    p_receiver_id     UUID    DEFAULT NULL,
    p_billing_address VARCHAR DEFAULT NULL,
    p_billing_email   VARCHAR DEFAULT NULL,
    p_tax_code        VARCHAR DEFAULT NULL,
    p_company_name    VARCHAR DEFAULT NULL,
    p_representative  VARCHAR DEFAULT NULL,
    INOUT p_receiver_out UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking        RECORD;
    v_receiver       RECORD;
    v_address        VARCHAR := NULLIF(btrim(p_billing_address), '');
    v_email          VARCHAR := lower(NULLIF(btrim(p_billing_email), ''));
    v_tax_code       VARCHAR := NULLIF(btrim(p_tax_code), '');
    v_company        VARCHAR := NULLIF(btrim(p_company_name), '');
    v_representative VARCHAR := NULLIF(btrim(p_representative), '');
    v_corp_deleted   TIMESTAMPTZ;
    v_corp_found     BOOLEAN;
BEGIN
    -- 1. Đơn đặt vé (khoá dòng để 2 yêu cầu xuất hoá đơn cùng lúc không cùng lọt qua)
    IF p_booking_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Mã đơn đặt vé (p_booking_id) không được để trống!';
    END IF;

    SELECT b.id, b.booking_code, b.user_id, b.status::TEXT AS status, b.final_amount,
           b.invoice_receiver_id
    INTO v_booking
    FROM public.booking b
    WHERE b.id = p_booking_id AND b.deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa!', p_booking_id;
    END IF;

    IF v_booking.status <> 'confirmed' THEN
        RAISE EXCEPTION 'Lỗi hoá đơn: Đơn "%" đang ở trạng thái "%". Chỉ xuất hoá đơn cho đơn đã thanh toán (confirmed)!',
            v_booking.booking_code, v_booking.status;
    END IF;

    IF COALESCE(v_booking.final_amount, 0) <= 0 THEN
        RAISE EXCEPTION 'Lỗi hoá đơn: Đơn "%" có tổng tiền 0đ (đã trả hết bằng điểm/khuyến mãi), không có gì để xuất hoá đơn!',
            v_booking.booking_code;
    END IF;

    IF v_booking.invoice_receiver_id IS NOT NULL THEN
        SELECT billing_email INTO v_email
        FROM public.invoice_receiver WHERE receiver_id = v_booking.invoice_receiver_id;
        RAISE EXCEPTION 'Đã xuất hoá đơn: Đơn "%" đã được xuất hoá đơn (gửi tới %). Mỗi đơn chỉ được xuất một hoá đơn!',
            v_booking.booking_code, COALESCE(v_email, 'người nhận đã lưu');
    END IF;

    -- 2. Chỉ được chọn một trong hai cách
    IF p_receiver_id IS NOT NULL
       AND (v_address IS NOT NULL OR v_email IS NOT NULL OR v_tax_code IS NOT NULL
            OR v_company IS NOT NULL OR v_representative IS NOT NULL) THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Hãy chọn thông tin xuất hoá đơn đã lưu HOẶC nhập thông tin mới, không làm cả hai!';
    END IF;

    IF p_receiver_id IS NOT NULL THEN
        -- 3a. Dùng thông tin đã lưu
        SELECT ir.receiver_id, ir.user_id, ir.tax_code, ir.billing_email
        INTO v_receiver
        FROM public.invoice_receiver ir
        WHERE ir.receiver_id = p_receiver_id AND ir.deleted_at IS NULL;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy: Thông tin xuất hoá đơn ID "%" không tồn tại hoặc đã bị xóa!', p_receiver_id;
        END IF;
        IF v_receiver.user_id <> v_booking.user_id THEN
            RAISE EXCEPTION 'Lỗi hoá đơn: Thông tin xuất hoá đơn "%" thuộc về khách hàng khác, không dùng được cho đơn "%"!',
                v_receiver.billing_email, v_booking.booking_code;
        END IF;
        IF v_receiver.tax_code IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM public.corporate_client
            WHERE tax_code = v_receiver.tax_code AND deleted_at IS NULL
        ) THEN
            RAISE EXCEPTION 'Lỗi hoá đơn: Doanh nghiệp có mã số thuế % đã ngừng nhận hoá đơn, hãy nhập thông tin xuất hoá đơn mới!',
                v_receiver.tax_code;
        END IF;
        p_receiver_out := v_receiver.receiver_id;
    ELSE
        -- 3b. Nhập thông tin mới: kiểm tra từng trường
        IF v_address IS NULL OR char_length(v_address) < 5 THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Địa chỉ xuất hoá đơn không được để trống và phải có ít nhất 5 ký tự!';
        END IF;
        IF char_length(v_address) > 255 THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Địa chỉ xuất hoá đơn tối đa 255 ký tự (đang có % ký tự)!', char_length(v_address);
        END IF;
        IF v_email IS NULL THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Email nhận hoá đơn không được để trống!';
        END IF;
        IF v_email !~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' OR char_length(v_email) > 100 THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Email nhận hoá đơn "%" không đúng định dạng (vd: ketoan@congty.vn)!', p_billing_email;
        END IF;

        IF v_tax_code IS NULL THEN
            IF v_company IS NOT NULL OR v_representative IS NOT NULL THEN
                RAISE EXCEPTION 'Lỗi nhập liệu: Hoá đơn doanh nghiệp cần có mã số thuế; nếu xuất cho cá nhân thì để trống tên công ty và người đại diện!';
            END IF;
        ELSE
            IF v_tax_code !~ '^[0-9]{10}(-[0-9]{3})?$' THEN
                RAISE EXCEPTION 'Lỗi nhập liệu: Mã số thuế "%" không hợp lệ (gồm 10 chữ số, chi nhánh thêm "-" và 3 chữ số, vd: 0312345678-001)!', v_tax_code;
            END IF;

            SELECT TRUE, deleted_at INTO v_corp_found, v_corp_deleted
            FROM public.corporate_client WHERE tax_code = v_tax_code;

            IF v_corp_found AND v_corp_deleted IS NOT NULL THEN
                RAISE EXCEPTION 'Lỗi hoá đơn: Doanh nghiệp có mã số thuế % đã ngừng nhận hoá đơn trên hệ thống!', v_tax_code;
            ELSIF NOT COALESCE(v_corp_found, FALSE) THEN
                -- MST mới: phải có tên công ty và người đại diện để tạo CORPORATE_CLIENT
                IF v_company IS NULL OR char_length(v_company) < 2 THEN
                    RAISE EXCEPTION 'Lỗi nhập liệu: Mã số thuế % chưa có trên hệ thống, cần nhập tên công ty (ít nhất 2 ký tự)!', v_tax_code;
                END IF;
                IF v_representative IS NULL OR char_length(v_representative) < 2 THEN
                    RAISE EXCEPTION 'Lỗi nhập liệu: Mã số thuế % chưa có trên hệ thống, cần nhập tên người đại diện (ít nhất 2 ký tự)!', v_tax_code;
                END IF;
                INSERT INTO public.corporate_client (tax_code, company_name, representative)
                VALUES (v_tax_code, v_company, v_representative);
            END IF;
        END IF;

        -- Thông tin trùng hệt bản đã lưu của khách -> dùng lại, không tạo bản trùng
        SELECT ir.receiver_id INTO p_receiver_out
        FROM public.invoice_receiver ir
        WHERE ir.user_id = v_booking.user_id
          AND ir.deleted_at IS NULL
          AND lower(ir.billing_email) = v_email
          AND lower(btrim(ir.billing_address)) = lower(v_address)
          AND ir.tax_code IS NOT DISTINCT FROM v_tax_code
        LIMIT 1;

        IF p_receiver_out IS NULL THEN
            INSERT INTO public.invoice_receiver (billing_address, billing_email, user_id, tax_code)
            VALUES (v_address, v_email, v_booking.user_id, v_tax_code)
            RETURNING receiver_id INTO p_receiver_out;
        END IF;
    END IF;

    -- 4. Gắn vào đơn
    UPDATE public.booking
    SET invoice_receiver_id = p_receiver_out,
        updated_at = now()
    WHERE id = p_booking_id;

    RAISE NOTICE '>>> Đã xuất hoá đơn cho đơn "%" (người nhận %).', v_booking.booking_code, p_receiver_out;
END;
$$;

-- =============================================================================
-- MỤC 2.3 (1.0 ĐIỂM): 2 STORED PROCEDURES TRUY VẤN DỮ LIỆU (TRẢ VỀ REFCURSOR)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- SP 2.3.1: Truy vấn danh sách đơn đặt vé (Join nhiều bảng + WHERE + ORDER BY)
-- Validate chặt p_sort_by và p_sort_dir; lọc deleted_at IS NULL ở tất cả các bảng
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_get_user_booking_history(
    p_user_id UUID DEFAULT NULL,
    p_status_filter VARCHAR(20) DEFAULT NULL,
    p_search VARCHAR(100) DEFAULT NULL,
    p_sort_by VARCHAR(30) DEFAULT 'created_at',
    p_sort_dir VARCHAR(4) DEFAULT 'DESC',
    INOUT p_refcursor REFCURSOR = 'cur_booking_history'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_search_pattern VARCHAR(120);
    v_sort_col VARCHAR(30);
    v_sort_order VARCHAR(4);
BEGIN
    IF p_user_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.users WHERE id = p_user_id AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Không tìm thấy: Khách hàng với ID "%" không tồn tại!', p_user_id;
    END IF;

    IF p_status_filter IS NOT NULL AND length(trim(p_status_filter)) > 0
       AND lower(trim(p_status_filter)) NOT IN ('pending', 'confirmed', 'cancelled', 'expired', 'refunded') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Trạng thái "%" phải thuộc (pending, confirmed, cancelled, expired, refunded)!', p_status_filter;
    END IF;

    v_sort_col := COALESCE(NULLIF(lower(trim(p_sort_by)), ''), 'created_at');
    IF v_sort_col NOT IN ('created_at', 'booking_time', 'final_amount', 'booking_code', 'show_time') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Cột sắp xếp "%" phải thuộc (created_at, booking_time, final_amount, booking_code, show_time)!', p_sort_by;
    END IF;

    v_sort_order := COALESCE(NULLIF(upper(trim(p_sort_dir)), ''), 'DESC');
    IF v_sort_order NOT IN ('ASC', 'DESC') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Chiều sắp xếp "%" chỉ chấp nhận ASC hoặc DESC!', p_sort_dir;
    END IF;

    -- Khong phan biet dau / hoa thuong (fn_search_norm o module user)
    v_search_pattern := public.fn_search_pattern(p_search);

    OPEN p_refcursor FOR
        SELECT
            b.id,
            b.booking_code,
            b.user_id,
            u.name AS customer_name,
            u.email AS customer_email,
            u.phone AS customer_phone,
            b.showtime_id,
            c.name AS cinema_name,
            r.name AS room_name,
            m.title::TEXT AS movie_title,
            st.start_time AS show_time,
            b.promotion_id,
            p.code AS promotion_code,
            b.invoice_receiver_id,
            b.booking_time,
            b.ticket_total,
            b.combo_total,
            b.discount_amount,
            b.points_used,
            b.points_earned,
            b.final_amount,
            b.status,
            b.expire_at,
            b.confirmed_at,
            b.created_at,
            (
                SELECT COUNT(*)::INT
                FROM public.booking_detail bd
                WHERE bd.booking_id = b.id AND bd.status <> 'cancelled' AND bd.deleted_at IS NULL
            ) AS seat_count
        FROM public.booking b
        INNER JOIN public.users u ON b.user_id = u.id AND u.deleted_at IS NULL
        INNER JOIN public.showtime st ON b.showtime_id = st.id AND st.deleted_at IS NULL
        INNER JOIN public.movie m ON st.movie_id = m.id AND m.deleted_at IS NULL
        INNER JOIN public.room r ON st.room_id = r.id AND r.deleted_at IS NULL
        INNER JOIN public.cinema c ON r.cinema_id = c.id AND c.deleted_at IS NULL
        LEFT JOIN public.promotion p ON b.promotion_id = p.id AND p.deleted_at IS NULL
        WHERE b.deleted_at IS NULL
          AND (p_user_id IS NULL OR b.user_id = p_user_id)
          AND (p_status_filter IS NULL OR length(trim(p_status_filter)) = 0 OR b.status::TEXT = lower(trim(p_status_filter)))
          AND (
              v_search_pattern IS NULL
              OR public.fn_search_norm(b.booking_code) LIKE v_search_pattern
              OR public.fn_search_norm(u.name) LIKE v_search_pattern
              OR public.fn_search_norm(u.email) LIKE v_search_pattern
              OR public.fn_search_norm(u.phone) LIKE v_search_pattern
              OR public.fn_search_norm(m.title) LIKE v_search_pattern
              OR public.fn_search_norm(c.name) LIKE v_search_pattern
          )
        ORDER BY
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'ASC'  THEN b.final_amount END ASC,
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'DESC' THEN b.final_amount END DESC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'ASC'  THEN b.booking_code END ASC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'DESC' THEN b.booking_code END DESC,
            CASE WHEN v_sort_col = 'show_time'    AND v_sort_order = 'ASC'  THEN st.start_time END ASC,
            CASE WHEN v_sort_col = 'show_time'    AND v_sort_order = 'DESC' THEN st.start_time END DESC,
            CASE WHEN v_sort_col = 'booking_time' AND v_sort_order = 'ASC'  THEN b.booking_time END ASC,
            CASE WHEN v_sort_col = 'booking_time' AND v_sort_order = 'DESC' THEN b.booking_time END DESC,
            CASE WHEN v_sort_col = 'created_at'   AND v_sort_order = 'ASC'  THEN b.created_at END ASC,
            b.created_at DESC;
END;
$$;


-- -----------------------------------------------------------------------------
-- SP 2.3.2: Báo cáo doanh thu theo suất chiếu
-- Aggregate (COUNT, SUM, AVG) + LEFT JOIN giữ cả suất có 0 đơn khi min_revenue=0
-- + GROUP BY + HAVING + WHERE + ORDER BY (lọc deleted_at IS NULL đầy đủ)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_report_showtime_revenue(
    p_from_date TIMESTAMPTZ DEFAULT NULL,
    p_to_date TIMESTAMPTZ DEFAULT NULL,
    p_min_revenue NUMERIC DEFAULT 0,
    p_movie_name VARCHAR(100) DEFAULT NULL,
    INOUT p_refcursor REFCURSOR = 'cur_showtime_revenue'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_from TIMESTAMPTZ := COALESCE(p_from_date, '2020-01-01 00:00:00+07'::TIMESTAMPTZ);
    v_to TIMESTAMPTZ := COALESCE(p_to_date, '2099-12-31 23:59:59+07'::TIMESTAMPTZ);
BEGIN
    IF v_from > v_to THEN
        RAISE EXCEPTION 'Lỗi khoảng ngày: Thời điểm bắt đầu (%) không được lớn hơn thời điểm kết thúc (%)!', v_from, v_to;
    END IF;

    IF COALESCE(p_min_revenue, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi tham số: Ngưỡng doanh thu tối thiểu (p_min_revenue) không được âm!';
    END IF;

    OPEN p_refcursor FOR
        SELECT
            st.id AS showtime_id,
            m.title::TEXT AS movie_title,
            c.name AS cinema_name,
            r.name AS room_name,
            st.start_time,
            COUNT(b.id)::INT AS total_bookings,
            COALESCE(SUM(b.ticket_total), 0)::NUMERIC(14,2) AS total_ticket_revenue,
            COALESCE(SUM(b.combo_total), 0)::NUMERIC(14,2) AS total_combo_revenue,
            COALESCE(SUM(b.discount_amount), 0)::NUMERIC(14,2) AS total_discount,
            COALESCE(SUM(b.final_amount), 0)::NUMERIC(14,2) AS total_revenue,
            ROUND(COALESCE(AVG(b.final_amount), 0), 2)::NUMERIC(14,2) AS avg_order_value
        FROM public.showtime st
        INNER JOIN public.movie m ON st.movie_id = m.id AND m.deleted_at IS NULL
        INNER JOIN public.room r ON st.room_id = r.id AND r.deleted_at IS NULL
        INNER JOIN public.cinema c ON r.cinema_id = c.id AND c.deleted_at IS NULL
        LEFT JOIN public.booking b
            ON st.id = b.showtime_id
           AND b.status = 'confirmed'
           AND b.deleted_at IS NULL
        WHERE st.deleted_at IS NULL
          AND st.start_time >= v_from
          AND st.start_time <= v_to
          AND (
              p_movie_name IS NULL
              OR length(trim(p_movie_name)) = 0
              OR m.title ILIKE '%' || trim(p_movie_name) || '%'
          )
        GROUP BY st.id, m.title::TEXT, c.name, r.name, st.start_time
        HAVING COALESCE(SUM(b.final_amount), 0) >= COALESCE(p_min_revenue, 0)
        ORDER BY total_revenue DESC, st.start_time ASC;
END;
$$;
