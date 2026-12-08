-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 1: USERS & MEMBERSHIP (MODULE MẪU)
-- FILE: 02_user_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 (Tạo ít nhất 5 dòng dữ liệu mẫu có ý nghĩa cho mỗi bảng)
-- =============================================================================

-- 1. Insert dữ liệu mẫu cho USERS (khách hàng, nhân viên và quản trị viên với thông tin thực tế)
INSERT INTO "users" ("id", "code", "name", "email", "phone", "dob", "province", "password", "salt", "role", "is_active")
VALUES
    -- Tài khoản mặc định chuyển từ UsersService. (password lần lượt: Admin123, admin123)
    ('e1abd85a-2f0b-496a-9b11-06978a5c8689', 'ADMIN', 'Nguyen Van Admin', 'admin@cgv.com', '0123456789', '1990-01-01', 'Hà Nội', '$2b$10$5oexF6y93SiYe6qvOjxNaOWR0hmKNvWDh86h.MhS8wD3jINvCs9fy', '$2b$10$5oexF6y93SiYe6qvOjxNaO', 'admin', true),
    ('9f30ce63-5c46-4ab5-8fba-9411bf6e30a5', 'STAFF-01', 'Giang Do', 'giang.do@tmc.com.vn', '0123456789', '1995-01-01', 'Hà Nội', '$2b$10$y1R.SiY8WQ0jINhYKyyaL.G1MXyc99TA6OSmwTHPjmf2lYVQAo6by', '$2b$10$y1R.SiY8WQ0jINhYKyyaL.', 'staff', true),
    ('d3898472-1438-4ab2-abb4-3e18d2e50c43', 'USR001', 'Nguyễn Văn An', 'nguyenvanan@gmail.com', '0912345678', '1995-05-15', 'Hồ Chí Minh', 'hash_pw_1', 'salt1', 'customer', true),
    ('5659de6b-2141-456f-b04d-cf99b7195927', 'USR002', 'Trần Thị Bình', 'tranbinh98@yahoo.com', '0987654321', '1998-10-20', 'Hà Nội', 'hash_pw_2', 'salt2', 'customer', true),
    ('e77285e8-dc07-4667-a3d8-2b832e7b757d', 'USR003', 'Lê Hoàng Cường', 'cuong.le@outlook.com', '0903112233', '2001-02-08', 'Đà Nẵng', 'hash_pw_3', 'salt3', 'customer', true),
    ('b19aa084-b81c-4a52-b98d-4a77170ba2a3', 'USR004', 'Phạm Minh Đức', 'ducpham_cgv@gmail.com', '0934556677', '1992-12-30', 'Hồ Chí Minh', 'hash_pw_4', 'salt4', 'staff', true),
    ('696845eb-cd86-4a5b-95f0-ecb63ec39e79', 'USR005', 'Võ Thảo Hạnh', 'thaohanh_vo@gmail.com', '0945998877', '2004-07-25', 'Cần Thơ', 'hash_pw_5', 'salt5', 'customer', true),
    ('e7f56bc8-e704-4097-ba21-03be509ac5b8', 'USR006', 'Hoàng Gia Khánh', 'khanh.hoang@cgv.vn', '0918223344', '1996-04-12', 'Hồ Chí Minh', 'hash_pw_6', 'salt6', 'staff', true),
    ('27a5534c-9bdd-4787-9bfa-d8bf0f4657d8', 'USR007', 'Trương Quốc Tuấn', 'admin.tuan@cgv.vn', '0909888999', '1990-01-18', 'Hồ Chí Minh', 'hash_pw_7', 'salt7', 'admin', true)
ON CONFLICT DO NOTHING;

-- 2. Insert dữ liệu mẫu cho MEMBERSHIP (5 thẻ hội viên tương ứng)
INSERT INTO "membership" ("id", "user_id", "member_code", "tier", "cgv_points", "total_points_earned", "tier_expiry_date", "is_active")
VALUES
    ('e160df42-0761-43ec-b95f-5aa88c4fa33d', 'd3898472-1438-4ab2-abb4-3e18d2e50c43', 'CGV-MB-001', 'standard', 120, 120, '2027-12-31', true),
    ('c8392c8d-d46c-45ca-99be-fb7abaa18437', '5659de6b-2141-456f-b04d-cf99b7195927', 'CGV-MB-002', 'vip', 850, 1450, '2027-12-31', true),
    ('bf4027e7-3d3a-476b-831c-5a9fcb003682', 'e77285e8-dc07-4667-a3d8-2b832e7b757d', 'CGV-MB-003', 'vvip', 2400, 3600, '2027-12-31', true),
    ('94cd2f44-ce6f-4b75-aeea-ee764f8ea02e', 'b19aa084-b81c-4a52-b98d-4a77170ba2a3', 'CGV-MB-004', 'standard', 0, 0, '2027-12-31', true),
    ('ca35cb21-2566-4313-a75c-bae80c719a61', '696845eb-cd86-4a5b-95f0-ecb63ec39e79', 'CGV-MB-005', 'standard', 50, 50, '2027-12-31', true)
ON CONFLICT ("id") DO NOTHING;

-- 3. Insert dữ liệu mẫu cho POINT_TRANSACTION (lịch sử tích / đổi điểm)
-- cgv_points, total_points_earned, tier của MEMBERSHIP là thuộc tính DẪN XUẤT (Mục 2.2.2):
-- không gõ tay mà để trigger trg_update_membership_derived_attributes tính lại từ
-- từng giao dịch theo đúng thứ tự thời gian (trigger cũng tự ghi balance_after).
-- Chạy lại được nhiều lần: chỉ nạp cho thẻ CHƯA có giao dịch nào; trước khi nạp thì
-- đưa thẻ về 0 điểm / standard để kết quả cuối đúng như bảng dưới:
--   CGV-MB-001: earn 120                           -> 120 điểm,  tích lũy 120,  standard
--   CGV-MB-002: earn 1000, earn 450, redeem 600    -> 850 điểm,  tích lũy 1450, vip
--   CGV-MB-003: earn 2000, earn 1600, redeem 1200  -> 2400 điểm, tích lũy 3600, vvip
--   CGV-MB-005: earn 80, expire 30                 -> 50 điểm,   tích lũy 80,   standard
--   (CGV-MB-004 là thẻ mới, chưa có giao dịch -> 0 điểm)
DO $$
DECLARE
    v_tx RECORD;
BEGIN
    CREATE TEMP TABLE tmp_seed_point_tx (
        ord           INT,
        membership_id UUID,
        type          public.point_transaction_type_enum,
        points        INT,
        reference_id  VARCHAR,
        note          TEXT,
        created_at    TIMESTAMPTZ
    ) ON COMMIT DROP;

    INSERT INTO tmp_seed_point_tx VALUES
        (1, 'e160df42-0761-43ec-b95f-5aa88c4fa33d', 'earn',   120,  'BK-SEED-001', 'Tích điểm đơn vé tháng 01/2026',    '2026-01-10 19:30+07'),
        (2, 'c8392c8d-d46c-45ca-99be-fb7abaa18437', 'earn',   1000, 'BK-SEED-002', 'Tích điểm đơn vé nhóm 10 người',    '2026-02-14 20:00+07'),
        (3, 'c8392c8d-d46c-45ca-99be-fb7abaa18437', 'earn',   450,  'BK-SEED-003', 'Tích điểm đơn vé kèm combo',        '2026-04-02 18:15+07'),
        (4, 'c8392c8d-d46c-45ca-99be-fb7abaa18437', 'redeem', 600,  'BK-SEED-004', 'Đổi điểm lấy 2 vé 2D miễn phí',     '2026-06-20 21:00+07'),
        (5, 'bf4027e7-3d3a-476b-831c-5a9fcb003682', 'earn',   2000, 'BK-SEED-005', 'Tích điểm thuê trọn phòng IMAX',    '2026-03-08 09:00+07'),
        (6, 'bf4027e7-3d3a-476b-831c-5a9fcb003682', 'earn',   1600, 'BK-SEED-006', 'Tích điểm đơn vé Sweetbox',         '2026-05-01 19:45+07'),
        (7, 'bf4027e7-3d3a-476b-831c-5a9fcb003682', 'redeem', 1200, 'BK-SEED-007', 'Đổi điểm lấy combo bắp nước lớn',   '2026-08-15 20:30+07'),
        (8, 'ca35cb21-2566-4313-a75c-bae80c719a61', 'earn',   80,   'BK-SEED-008', 'Tích điểm đơn vé học sinh',         '2026-02-01 15:00+07'),
        (9, 'ca35cb21-2566-4313-a75c-bae80c719a61', 'expire', 30,   NULL,          'Hết hạn điểm tích lũy quá 6 tháng', '2026-08-01 00:00+07');

    -- Bỏ các thẻ đã có lịch sử giao dịch (đã nạp trước đó hoặc đã phát sinh thật)
    DELETE FROM tmp_seed_point_tx t
    WHERE EXISTS (SELECT 1 FROM public.point_transaction pt WHERE pt.membership_id = t.membership_id)
       OR NOT EXISTS (SELECT 1 FROM public.membership m WHERE m.id = t.membership_id);

    UPDATE public.membership m
    SET cgv_points = 0, total_points_earned = 0, tier = 'standard'
    WHERE m.id IN (SELECT membership_id FROM tmp_seed_point_tx);

    FOR v_tx IN SELECT * FROM tmp_seed_point_tx ORDER BY ord LOOP
        -- balance_after = 0 chỉ là giá trị tạm, trigger BEFORE INSERT sẽ ghi đè
        INSERT INTO public.point_transaction
            (membership_id, type, points, balance_after, reference_id, note, created_at)
        VALUES
            (v_tx.membership_id, v_tx.type, v_tx.points, 0, v_tx.reference_id, v_tx.note, v_tx.created_at);
    END LOOP;
END;
$$;

-- 4. Insert dữ liệu mẫu cho CORPORATE_CLIENT (doanh nghiệp nhận hóa đơn VAT, tên & MST giả lập)
INSERT INTO "corporate_client" ("tax_code", "company_name", "representative")
VALUES
    ('0312345678',     'Công ty TNHH Phần mềm Sao Mai',            'Nguyễn Hữu Phước'),
    ('0109876543',     'Công ty Cổ phần Truyền thông Biển Xanh',   'Lê Thị Thu Hà'),
    ('0401122334',     'Công ty TNHH Du lịch Sông Hàn',            'Trần Minh Quân'),
    ('0312345678-001', 'Công ty TNHH Phần mềm Sao Mai - CN Thủ Đức','Phạm Gia Bảo'),
    ('1800556677',     'Công ty Cổ phần Giáo dục Ánh Dương',       'Võ Ngọc Trâm')
ON CONFLICT ("tax_code") DO NOTHING;

-- 5. Insert dữ liệu mẫu cho INVOICE_RECEIVER
-- 5 người nhận hóa đơn doanh nghiệp (có tax_code) + 2 người nhận hóa đơn cá nhân (tax_code NULL).
INSERT INTO "invoice_receiver" ("receiver_id", "billing_address", "billing_email", "user_id", "tax_code")
VALUES
    ('7b000001-0000-4000-8000-000000000001', '12 Nguyễn Văn Bảo, Phường 4, Gò Vấp, TP.HCM',       'ketoan@saomai-soft.vn',     'd3898472-1438-4ab2-abb4-3e18d2e50c43', '0312345678'),
    ('7b000002-0000-4000-8000-000000000002', '45 Láng Hạ, Đống Đa, Hà Nội',                       'invoice@bienxanh-media.vn', '5659de6b-2141-456f-b04d-cf99b7195927', '0109876543'),
    ('7b000003-0000-4000-8000-000000000003', '88 Bạch Đằng, Hải Châu, Đà Nẵng',                   'finance@songhan-travel.vn', 'e77285e8-dc07-4667-a3d8-2b832e7b757d', '0401122334'),
    ('7b000004-0000-4000-8000-000000000004', '216 Võ Văn Ngân, Bình Thọ, Thủ Đức, TP.HCM',         'cn.thuduc@saomai-soft.vn',  'b19aa084-b81c-4a52-b98d-4a77170ba2a3', '0312345678-001'),
    ('7b000005-0000-4000-8000-000000000005', '30 Đường 3/2, Xuân Khánh, Ninh Kiều, Cần Thơ',       'hoadon@anhduong-edu.vn',    '696845eb-cd86-4a5b-95f0-ecb63ec39e79', '1800556677'),
    ('7b000006-0000-4000-8000-000000000006', '102 Lê Lợi, Bến Nghé, Quận 1, TP.HCM',              'nguyenvanan@gmail.com',     'd3898472-1438-4ab2-abb4-3e18d2e50c43', NULL),
    ('7b000007-0000-4000-8000-000000000007', '7 Trần Hưng Đạo, Hoàn Kiếm, Hà Nội',                'tranbinh98@yahoo.com',      '5659de6b-2141-456f-b04d-cf99b7195927', NULL)
ON CONFLICT ("receiver_id") DO NOTHING;
