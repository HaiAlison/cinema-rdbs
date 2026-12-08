-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 1: USERS & MEMBERSHIP (MODULE MẪU)
-- FILE: 06_user_module_demo_tests.sql
-- YÊU CẦU: Chuẩn bị các câu lệnh mẫu để TEST & DEMO khi báo cáo
-- =============================================================================

-- =============================================================================
-- 1. TEST MỤC 2.1: STORED PROCEDURES (INSERT, UPDATE, DELETE)
-- =============================================================================

-- Case 1.1: INSERT thành công
DO $$
DECLARE
    v_id UUID;
BEGIN
    CALL sp_insert_user(
        'DEMO01', 
        'Demo Người Dùng Mới', 
        'demo_user01@gmail.com', 
        '0912999888', 
        '2000-01-01', 
        'Hồ Chí Minh', 
        'pass123', 
        'customer', 
        v_id
    );
    RAISE NOTICE 'Created User with ID: %', v_id;
END;
$$;

-- Case 1.2: INSERT thất bại do tuổi < 13 (Test thông báo lỗi cụ thể)
-- KỲ VỌNG: Lỗi "Khách hàng sinh ngày ... chưa đủ 13 tuổi"
DO $$
DECLARE v_id UUID;
BEGIN
    CALL sp_insert_user('DEMO_FAIL', 'Bé Nhỏ', 'kid@gmail.com', '0912111222', '2020-01-01', 'Hà Nội', 'pass', 'customer', v_id);
    RAISE EXCEPTION 'FAIL 1.2: lẽ ra phải bị chặn (chưa đủ 13 tuổi)';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL 1.2%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 1.2] Bị chặn đúng: %', SQLERRM;
END;
$$;

-- Case 1.3: INSERT thất bại do Email sai định dạng
-- KỲ VỌNG: Lỗi "Địa chỉ email không đúng định dạng chuẩn"
DO $$
DECLARE v_id UUID;
BEGIN
    CALL sp_insert_user('DEMO_FAIL2', 'User Sai Mail', 'not-an-email', '0912111222', '1995-01-01', 'Hà Nội', 'pass', 'customer', v_id);
    RAISE EXCEPTION 'FAIL 1.3: lẽ ra phải bị chặn (email sai định dạng)';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL 1.3%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 1.3] Bị chặn đúng: %', SQLERRM;
END;
$$;

-- Case 1.4: UPDATE thông tin người dùng
CALL sp_update_user(
    'd3898472-1438-4ab2-abb4-3e18d2e50c43', 
    'Nguyễn Văn An (Đã Đổi Tên)', 
    '0912345999', 
    'Đà Nẵng', 
    true
);

-- Case 1.5: DELETE - Test trường hợp bị từ chối do có điểm hoặc đơn vé
-- KỲ VỌNG: Bị từ chối vì còn điểm CGV Points
DO $$
BEGIN
    CALL sp_delete_user('d3898472-1438-4ab2-abb4-3e18d2e50c43');
    RAISE EXCEPTION 'FAIL 1.5: lẽ ra phải bị chặn (còn điểm / còn đơn vé)';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL 1.5%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 1.5] Bị chặn đúng: %', SQLERRM;
END;
$$;


-- =============================================================================
-- 2. TEST MỤC 2.2: TRIGGERS
-- =============================================================================

-- Case 2.1: Test Trigger 2.2.1 (Kiểm tra vi phạm số dư điểm khi đổi)
-- KỲ VỌNG: Lỗi "Hội viên [CGV-MB-001] hiện chỉ có 120 điểm, không đủ để đổi 500 điểm!"
DO $$
BEGIN
    INSERT INTO "point_transaction" ("membership_id", "type", "points", "balance_after")
    VALUES ('e160df42-0761-43ec-b95f-5aa88c4fa33d', 'redeem', 500, 0);
    RAISE EXCEPTION 'FAIL 2.1: lẽ ra phải bị chặn (đổi quá số dư)';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL 2.1%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 2.1] Bị chặn đúng: %', SQLERRM;
END;
$$;

-- Case 2.2: Test Trigger 2.2.2 (Tự động cập nhật thuộc tính dẫn xuất & thăng hạng VIP)
-- Cộng 900 điểm -> Tổng tích lũy thành 120 + 900 = 1020 (Đạt mốc >= 1000 để lên hạng VIP)
INSERT INTO "point_transaction" ("membership_id", "type", "points", "balance_after", "created_at")
VALUES ('e160df42-0761-43ec-b95f-5aa88c4fa33d', 'earn', 900, 0, now());

-- Kiểm tra lại bảng membership xem tier đã tự động chuyển sang 'vip' chưa:
SELECT member_code, cgv_points, total_points_earned, tier 
FROM "membership" 
WHERE id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';


-- Case 2.3: Sổ cái chỉ thêm - UPDATE / DELETE trên point_transaction bị chặn,
-- điểm và hạng thẻ giữ nguyên. Sửa sai bằng giao dịch 'adjust' thì thẻ tự tính lại.
DO $$
DECLARE
    v_before RECORD;
    v_after  RECORD;
BEGIN
    SELECT cgv_points, total_points_earned, tier INTO v_before
    FROM "membership" WHERE id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';

    BEGIN
        UPDATE "point_transaction" SET points = 1
        WHERE membership_id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';
        RAISE EXCEPTION 'FAIL 2.3a: lẽ ra phải chặn UPDATE point_transaction';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
        RAISE NOTICE '[PASS 2.3a] Chặn UPDATE: %', SQLERRM;
    END;

    BEGIN
        DELETE FROM "point_transaction"
        WHERE membership_id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';
        RAISE EXCEPTION 'FAIL 2.3b: lẽ ra phải chặn DELETE point_transaction';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
        RAISE NOTICE '[PASS 2.3b] Chặn DELETE: %', SQLERRM;
    END;

    SELECT cgv_points, total_points_earned, tier INTO v_after
    FROM "membership" WHERE id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';
    IF v_after IS DISTINCT FROM v_before THEN
        RAISE EXCEPTION 'FAIL 2.3c: thẻ bị thay đổi % -> %', v_before, v_after;
    END IF;
    RAISE NOTICE '[PASS 2.3c] Thẻ giữ nguyên: % điểm, tổng tích luỹ %, hạng %',
        v_after.cgv_points, v_after.total_points_earned, v_after.tier;

    -- Sửa sai đúng cách: thêm giao dịch 'adjust' âm (thử trong subblock rồi hoàn tác).
    BEGIN
        INSERT INTO "point_transaction" ("membership_id", "type", "points", "balance_after", "note")
        VALUES ('e160df42-0761-43ec-b95f-5aa88c4fa33d', 'adjust', -100, 0, 'Thu hồi điểm cộng nhầm');
        SELECT cgv_points, total_points_earned, tier INTO v_after
        FROM "membership" WHERE id = 'e160df42-0761-43ec-b95f-5aa88c4fa33d';
        IF v_after.cgv_points <> v_before.cgv_points - 100 THEN
            RAISE EXCEPTION 'FAIL 2.3d: adjust -100 nhưng điểm là %', v_after.cgv_points;
        END IF;
        RAISE NOTICE '[PASS 2.3d] Adjust -100: % điểm, tổng tích luỹ %, hạng %',
            v_after.cgv_points, v_after.total_points_earned, v_after.tier;
        RAISE EXCEPTION 'ROLLBACK_ADJUST';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'ROLLBACK_ADJUST' THEN RAISE; END IF;
    END;
END;
$$;


-- =============================================================================
-- 3. TEST MỤC 2.3: QUERY STORED PROCEDURES
-- =============================================================================

-- Test Procedure 1 (Query có WHERE và ORDER BY)
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    CALL sp_get_users_with_membership(NULL, NULL, cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'User: % - Code: % - Tier: % - Points: %', rec.user_name, rec.user_code, rec.tier, rec.cgv_points;
    END LOOP;
    CLOSE cur;
END;
$$;

-- Test Procedure 2 (Query có Aggregate + GROUP BY + HAVING + WHERE + ORDER BY)
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    CALL sp_report_user_spending_by_tier(NULL, 100000, cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Top Spender: % - Tier: % - Total: %', rec.user_name, rec.membership_tier, rec.total_amount_spent;
    END LOOP;
    CLOSE cur;
END;
$$;


-- =============================================================================
-- 4. TEST MỤC 2.4: FUNCTIONS
-- =============================================================================

-- Test Function 1 (Dùng CURSOR + LOOP + IF tính voucher % theo lịch sử booking)
SELECT 
    u.id, 
    u.name, 
    fn_calculate_user_loyalty_voucher(u.id) AS voucher_percent
FROM "users" u
WHERE u.deleted_at IS NULL;

-- Test Function 2 (Dùng CURSOR + LOOP + IF kiểm toán lịch sử giao dịch điểm)
SELECT 
    m.id, 
    m.member_code, 
    fn_audit_user_point_history(m.id, EXTRACT(YEAR FROM CURRENT_DATE)::INT) AS error_discrepancy_count
FROM "membership" m;


-- =============================================================================
-- 5. TEST MỤC 1.1: RÀNG BUỘC BẢNG CORPORATE_CLIENT / INVOICE_RECEIVER
-- =============================================================================
DO $$
BEGIN
    INSERT INTO "corporate_client" ("tax_code", "company_name", "representative")
    VALUES ('12345', 'Công ty Sai MST', 'Người Đại Diện');
    RAISE EXCEPTION 'FAIL 5.1: lẽ ra phải chặn mã số thuế sai định dạng';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 5.1] CHECK mã số thuế: %', SQLERRM;
END;
$$;

DO $$
BEGIN
    INSERT INTO "invoice_receiver" ("billing_address", "billing_email", "user_id", "tax_code")
    VALUES ('12 Nguyễn Văn Bảo, Gò Vấp', 'ketoan@saomai-soft.vn',
            'd3898472-1438-4ab2-abb4-3e18d2e50c43', '9999999999');
    RAISE EXCEPTION 'FAIL 5.2: lẽ ra phải chặn mã số thuế chưa đăng ký';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 5.2] FK doanh nghiệp: %', SQLERRM;
END;
$$;

DO $$
BEGIN
    INSERT INTO "invoice_receiver" ("billing_address", "billing_email", "user_id", "tax_code")
    VALUES ('12 Nguyễn Văn Bảo, Gò Vấp', 'khong-phai-email',
            'd3898472-1438-4ab2-abb4-3e18d2e50c43', NULL);
    RAISE EXCEPTION 'FAIL 5.3: lẽ ra phải chặn email sai định dạng';
EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE '[PASS 5.3] CHECK email hóa đơn: %', SQLERRM;
END;
$$;

-- Danh sách người nhận hóa đơn kèm doanh nghiệp (NULL = hóa đơn cá nhân)
SELECT u.code, ir.billing_email, ir.tax_code, cc.company_name
FROM "invoice_receiver" ir
JOIN "users" u ON u.id = ir.user_id
LEFT JOIN "corporate_client" cc ON cc.tax_code = ir.tax_code
ORDER BY u.code, cc.company_name NULLS LAST;
