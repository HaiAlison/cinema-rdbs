SET client_encoding = 'UTF8';

BEGIN;


-- 0. CHUẨN HÓA DỮ LIỆU room_type CŨ (NẾU CÓ TỪ MIGRATION) & VALIDATE CONSTRAINT
--    (Chạy sau khi File 01 đã commit ALTER TYPE ADD VALUE -> không bao giờ dính 55P04)


UPDATE public.room
SET room_type = CASE
    WHEN room_type::TEXT = 'ultra_4dx' THEN '4dx'::public.room_room_type_enum
    ELSE 'standard'::public.room_room_type_enum
END
WHERE room_type IS NOT NULL
  AND room_type::TEXT NOT IN ('standard', 'imax', '4dx');

ALTER TABLE public.room VALIDATE CONSTRAINT chk_room_type_eerd;



-- 1. NẠP DỮ LIỆU BẢNG SEAT_TYPE (5 DÒNG >= 5 YÊU CẦU RUBRIC 1.2, 4 MÃ CODE EERD)


INSERT INTO public.seat_type (
    id, name, code, surcharge, color, description, is_active
) VALUES
(
    '31111111-1111-4111-8111-111111111101'::UUID,
    'Ghế thường',
    'standard'::public.seat_type_code_enum,
    0.00,
    '#9E9E9E',
    'Ghế tiêu chuẩn (Standard Seat)',
    true
),
(
    '31111111-1111-4111-8111-111111111102'::UUID,
    'Ghế VIP',
    'vip'::public.seat_type_code_enum,
    20000.00,
    '#FF9800',
    'Ghế VIP vị trí trung tâm, độ ngả rộng và có cổng sạc USB',
    true
),
(
    '31111111-1111-4111-8111-111111111103'::UUID,
    'Ghế VIP Gold',
    'vip'::public.seat_type_code_enum,
    35000.00,
    '#FFC107',
    'Ghế VIP hạng cao cấp bọc da, tựa đầu mở rộng và khay đặt nước riêng',
    true
),
(
    '31111111-1111-4111-8111-111111111104'::UUID,
    'Ghế đôi Sweetbox',
    'sweetbox'::public.seat_type_code_enum,
    45000.00,
    '#E91E63',
    'Ghế đôi Sweetbox có vách ngăn riêng tư',
    true
),
(
    '31111111-1111-4111-8111-111111111105'::UUID,
    'Ghế Deluxe',
    'deluxe'::public.seat_type_code_enum,
    60000.00,
    '#673AB7',
    'Ghế hạng sang có gác chân tự động, dành cho phòng IMAX và 4DX',
    true
)
ON CONFLICT (lower(trim(name))) WHERE deleted_at IS NULL DO UPDATE SET
    code        = EXCLUDED.code,
    surcharge   = EXCLUDED.surcharge,
    color       = EXCLUDED.color,
    description = EXCLUDED.description,
    is_active   = EXCLUDED.is_active,
    updated_at  = now(),
    deleted_at  = NULL;

-- 2. NẠP DỮ LIỆU BẢNG CINEMA (7 CỤM RẠP TP.HCM >= 5 DÒNG)

INSERT INTO public.cinema (
    id, name, phone, address, ward, city, fax, hotline,
    image_urls, description, lat, long, link_ggmap, is_active
) VALUES
(
    '32111111-1111-4111-8111-111111111101'::UUID,
    'CGV Sư Vạn Hạnh',
    '19001530',
    '11 Sư Vạn Hạnh, Phường Hoà Hưng, TP.HCM',
    'Phường Hoà Hưng',
    'TP.HCM',
    '02838620001',
    '19006017',
    ARRAY[
        'https://cdn.cgv.vn/cinemas/su-van-hanh-lobby.jpg',
        'https://cdn.cgv.vn/cinemas/su-van-hanh-imax.jpg'
    ]::VARCHAR[],
    'Cụm rạp lớn tích hợp IMAX và 4DX',
    10.7769, 106.6673,
    'https://maps.google.com/?q=10.7769,106.6673',
    true
),
(
    '32111111-1111-4111-8111-111111111102'::UUID,
    'CGV Landmark 81',
    '19001530',
    '720A Điện Biên Phủ, Phường Thạnh Mỹ Tây, TP.HCM',
    'Phường Thạnh Mỹ Tây',
    'TP.HCM',
    '02838620002',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/landmark-81-imax.jpg']::VARCHAR[],
    'Cụm rạp cao cấp tích hợp IMAX, 4DX và phòng chiếu tiêu chuẩn',
    10.7950, 106.7218,
    'https://maps.google.com/?q=10.7950,106.7218',
    true
),
(
    '32111111-1111-4111-8111-111111111103'::UUID,
    'CGV SC VivoCity',
    '19001530',
    '1058 Nguyễn Văn Linh, Phường Tân Hưng, TP.HCM',
    'Phường Tân Hưng',
    'TP.HCM',
    '02838620003',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/vivo-city-4dx.jpg']::VARCHAR[],
    'Cụm rạp IMAX và 4DX khu Nam Sài Gòn',
    10.7289, 106.7001,
    'https://maps.google.com/?q=10.7289,106.7001',
    true
),
(
    '32111111-1111-4111-8111-111111111104'::UUID,
    'CGV Hùng Vương Plaza',
    '19001530',
    '126 Hồng Bàng, Phường Chợ Lớn, TP.HCM',
    'Phường Chợ Lớn',
    'TP.HCM',
    '02838620004',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/hung-vuong-lobby.jpg']::VARCHAR[],
    'Cụm rạp IMAX và phòng chiếu tiêu chuẩn khu Chợ Lớn',
    10.7554, 106.6657,
    'https://maps.google.com/?q=10.7554,106.6657',
    true
),
(
    '32111111-1111-4111-8111-111111111105'::UUID,
    'CGV Giga Mall',
    '19001530',
    '240 Phạm Văn Đồng, Phường Hiệp Bình, TP.HCM',
    'Phường Hiệp Bình',
    'TP.HCM',
    '02838620005',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/giga-mall-4dx.jpg']::VARCHAR[],
    'Tổ hợp giải trí Phạm Văn Đồng với phòng chiếu 4DX',
    10.8277, 106.7197,
    'https://maps.google.com/?q=10.8277,106.7197',
    true
),
(
    '32111111-1111-4111-8111-111111111106'::UUID,
    'CGV Vincom Thủ Đức',
    '19001530',
    '216 Võ Văn Ngân, Phường Thủ Đức, TP.HCM',
    'Phường Thủ Đức',
    'TP.HCM',
    '02838620006',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/vincom-thu-duc-lobby.jpg']::VARCHAR[],
    'CGV trung tâm khu vực Thủ Đức',
    10.8517, 106.7621,
    'https://maps.google.com/?q=10.8517,106.7621',
    true
),
(
    '32111111-1111-4111-8111-111111111107'::UUID,
    'CGV Pearl Plaza',
    '19001530',
    '561A Điện Biên Phủ, Phường Thạnh Mỹ Tây, TP.HCM',
    'Phường Thạnh Mỹ Tây',
    'TP.HCM',
    '02838620007',
    '19006017',
    ARRAY['https://cdn.cgv.vn/cinemas/pearl-plaza-lobby.jpg']::VARCHAR[],
    'Cụm rạp tiêu chuẩn quốc tế',
    10.7981, 106.7190,
    'https://maps.google.com/?q=10.7981,106.7190',
    true
)
ON CONFLICT (lower(trim(name))) WHERE deleted_at IS NULL DO UPDATE SET
    phone       = EXCLUDED.phone,
    address     = EXCLUDED.address,
    ward        = EXCLUDED.ward,
    city        = EXCLUDED.city,
    fax         = EXCLUDED.fax,
    hotline     = EXCLUDED.hotline,
    image_urls  = EXCLUDED.image_urls,
    description = EXCLUDED.description,
    lat         = EXCLUDED.lat,
    long        = EXCLUDED.long,
    link_ggmap  = EXCLUDED.link_ggmap,
    is_active   = EXCLUDED.is_active,
    updated_at  = now();



-- 3. NẠP DỮ LIỆU BẢNG ROOM (31 PHÒNG - ĐÚNG 3 LOẠI EERD) & BẢNG SEAT (3.276 GHẾ)
--    Sơ đồ bố trí ghế (dùng đủ cả 5 hạng seat_type & đúng luật tương thích Mục 2.2.1):
--      * imax     (12x12 = 144 ghế): A-C Ghế thường | D-G Ghế VIP | H-I Ghế VIP Gold | J-K Ghế Deluxe | L Sweetbox
--      * 4dx      (10x10 = 100 ghế): A-B Ghế thường | C-F Ghế VIP | G Ghế VIP Gold   | H-J Ghế Deluxe (không lắp sweetbox)
--      * standard (10x10 = 100 ghế): A-D Ghế thường | E-H Ghế VIP | I Ghế VIP Gold   | J Sweetbox     (không lắp deluxe)


WITH room_seed(room_seq, room_id, cinema_id, cinema_name, room_name, room_type) AS (
    VALUES
        -- CGV Sư Vạn Hạnh (5 phòng -> Flagship)
        ( 1, '33111111-1111-4111-8111-111111111101'::UUID, '32111111-1111-4111-8111-111111111101'::UUID, 'CGV Sư Vạn Hạnh',      'IMAX Theater',  'imax'),
        ( 2, '33111111-1111-4111-8111-111111111102'::UUID, '32111111-1111-4111-8111-111111111101'::UUID, 'CGV Sư Vạn Hạnh',      '4DX Theater',   '4dx'),
        ( 3, '33111111-1111-4111-8111-111111111103'::UUID, '32111111-1111-4111-8111-111111111101'::UUID, 'CGV Sư Vạn Hạnh',      'Cinema 03',     'standard'),
        ( 4, '33111111-1111-4111-8111-111111111104'::UUID, '32111111-1111-4111-8111-111111111101'::UUID, 'CGV Sư Vạn Hạnh',      'Cinema 04',     'standard'),
        ( 5, '33111111-1111-4111-8111-111111111105'::UUID, '32111111-1111-4111-8111-111111111101'::UUID, 'CGV Sư Vạn Hạnh',      'Cinema 05',     'standard'),

        -- CGV Landmark 81 (5 phòng -> Flagship)
        ( 6, '33111111-1111-4111-8111-111111111106'::UUID, '32111111-1111-4111-8111-111111111102'::UUID, 'CGV Landmark 81',      'IMAX Landmark', 'imax'),
        ( 7, '33111111-1111-4111-8111-111111111107'::UUID, '32111111-1111-4111-8111-111111111102'::UUID, 'CGV Landmark 81',      '4DX Landmark',  '4dx'),
        ( 8, '33111111-1111-4111-8111-111111111108'::UUID, '32111111-1111-4111-8111-111111111102'::UUID, 'CGV Landmark 81',      'Cinema 03',     'standard'),
        ( 9, '33111111-1111-4111-8111-111111111109'::UUID, '32111111-1111-4111-8111-111111111102'::UUID, 'CGV Landmark 81',      'Cinema 04',     'standard'),
        (10, '33111111-1111-4111-8111-111111111110'::UUID, '32111111-1111-4111-8111-111111111102'::UUID, 'CGV Landmark 81',      'Cinema 05',     'standard'),

        -- CGV SC VivoCity (5 phòng -> Flagship)
        (11, '33111111-1111-4111-8111-111111111111'::UUID, '32111111-1111-4111-8111-111111111103'::UUID, 'CGV SC VivoCity',      'IMAX Vivo',     'imax'),
        (12, '33111111-1111-4111-8111-111111111112'::UUID, '32111111-1111-4111-8111-111111111103'::UUID, 'CGV SC VivoCity',      '4DX Vivo',      '4dx'),
        (13, '33111111-1111-4111-8111-111111111113'::UUID, '32111111-1111-4111-8111-111111111103'::UUID, 'CGV SC VivoCity',      'Cinema 03',     'standard'),
        (14, '33111111-1111-4111-8111-111111111114'::UUID, '32111111-1111-4111-8111-111111111103'::UUID, 'CGV SC VivoCity',      'Cinema 04',     'standard'),
        (15, '33111111-1111-4111-8111-111111111115'::UUID, '32111111-1111-4111-8111-111111111103'::UUID, 'CGV SC VivoCity',      'Cinema 05',     'standard'),

        -- CGV Hùng Vương Plaza (4 phòng -> Premium)
        (16, '33111111-1111-4111-8111-111111111116'::UUID, '32111111-1111-4111-8111-111111111104'::UUID, 'CGV Hùng Vương Plaza', 'IMAX Chợ Lớn',  'imax'),
        (17, '33111111-1111-4111-8111-111111111117'::UUID, '32111111-1111-4111-8111-111111111104'::UUID, 'CGV Hùng Vương Plaza', 'Cinema 02',     'standard'),
        (18, '33111111-1111-4111-8111-111111111118'::UUID, '32111111-1111-4111-8111-111111111104'::UUID, 'CGV Hùng Vương Plaza', 'Cinema 03',     'standard'),
        (19, '33111111-1111-4111-8111-111111111119'::UUID, '32111111-1111-4111-8111-111111111104'::UUID, 'CGV Hùng Vương Plaza', 'Cinema 04',     'standard'),

        -- CGV Giga Mall (4 phòng -> Premium)
        (20, '33111111-1111-4111-8111-111111111120'::UUID, '32111111-1111-4111-8111-111111111105'::UUID, 'CGV Giga Mall',        '4DX Giga',      '4dx'),
        (21, '33111111-1111-4111-8111-111111111121'::UUID, '32111111-1111-4111-8111-111111111105'::UUID, 'CGV Giga Mall',        'Cinema 02',     'standard'),
        (22, '33111111-1111-4111-8111-111111111122'::UUID, '32111111-1111-4111-8111-111111111105'::UUID, 'CGV Giga Mall',        'Cinema 03',     'standard'),
        (23, '33111111-1111-4111-8111-111111111123'::UUID, '32111111-1111-4111-8111-111111111105'::UUID, 'CGV Giga Mall',        'Cinema 04',     'standard'),

        -- CGV Vincom Thủ Đức (4 phòng -> Standard)
        (24, '33111111-1111-4111-8111-111111111124'::UUID, '32111111-1111-4111-8111-111111111106'::UUID, 'CGV Vincom Thủ Đức',   'Cinema 01',     'standard'),
        (25, '33111111-1111-4111-8111-111111111125'::UUID, '32111111-1111-4111-8111-111111111106'::UUID, 'CGV Vincom Thủ Đức',   'Cinema 02',     'standard'),
        (26, '33111111-1111-4111-8111-111111111126'::UUID, '32111111-1111-4111-8111-111111111106'::UUID, 'CGV Vincom Thủ Đức',   'Cinema 03',     'standard'),
        (27, '33111111-1111-4111-8111-111111111127'::UUID, '32111111-1111-4111-8111-111111111106'::UUID, 'CGV Vincom Thủ Đức',   'Cinema 04',     'standard'),

        -- CGV Pearl Plaza (4 phòng -> Standard)
        (28, '33111111-1111-4111-8111-111111111128'::UUID, '32111111-1111-4111-8111-111111111107'::UUID, 'CGV Pearl Plaza',      'Cinema 01',     'standard'),
        (29, '33111111-1111-4111-8111-111111111129'::UUID, '32111111-1111-4111-8111-111111111107'::UUID, 'CGV Pearl Plaza',      'Cinema 02',     'standard'),
        (30, '33111111-1111-4111-8111-111111111130'::UUID, '32111111-1111-4111-8111-111111111107'::UUID, 'CGV Pearl Plaza',      'Cinema 03',     'standard'),
        (31, '33111111-1111-4111-8111-111111111131'::UUID, '32111111-1111-4111-8111-111111111107'::UUID, 'CGV Pearl Plaza',      'Cinema 04',     'standard')
),
upserted_rooms AS (
    INSERT INTO public.room (id, cinema_id, name, room_type)
    SELECT
        rs.room_id,
        c.id,
        rs.room_name,
        rs.room_type::public.room_room_type_enum
    FROM room_seed rs
    INNER JOIN public.cinema c
        ON (c.id = rs.cinema_id OR lower(trim(c.name)) = lower(trim(rs.cinema_name)))
       AND c.deleted_at IS NULL
    ON CONFLICT (cinema_id, name) DO UPDATE SET
        room_type  = EXCLUDED.room_type,
        updated_at = now(),
        deleted_at = NULL
    RETURNING id AS room_id, cinema_id, room_type, name
),
rooms_with_seq AS (
    SELECT DISTINCT ON (ur.room_id)
        ur.room_id,
        ur.room_type,
        rs.room_seq
    FROM upserted_rooms ur
    INNER JOIN public.cinema c ON c.id = ur.cinema_id
    INNER JOIN room_seed rs
        ON rs.room_id = ur.room_id
        OR (lower(trim(rs.cinema_name)) = lower(trim(c.name)) AND lower(trim(rs.room_name)) = lower(trim(ur.name)))
    ORDER BY ur.room_id, (rs.room_id = ur.room_id) DESC
),
seat_layout AS (
    SELECT
        ('34' || lpad(ur.room_seq::TEXT, 6, '0') || '-1111-4111-8111-' || lpad(((ascii(row_char) - 64) * 100 + col_num)::TEXT, 12, '0'))::UUID AS seat_id,
        ur.room_id,
        row_char AS seat_row,
        col_num::VARCHAR(10) AS seat_col,
        CASE
            WHEN ur.room_type = 'imax'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B','C')     THEN '31111111-1111-4111-8111-111111111101'::UUID
                    WHEN row_char IN ('D','E','F','G') THEN '31111111-1111-4111-8111-111111111102'::UUID
                    WHEN row_char IN ('H','I')         THEN '31111111-1111-4111-8111-111111111103'::UUID
                    WHEN row_char IN ('J','K')         THEN '31111111-1111-4111-8111-111111111105'::UUID
                    ELSE                                    '31111111-1111-4111-8111-111111111104'::UUID
                END
            WHEN ur.room_type = '4dx'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B')         THEN '31111111-1111-4111-8111-111111111101'::UUID
                    WHEN row_char IN ('C','D','E','F') THEN '31111111-1111-4111-8111-111111111102'::UUID
                    WHEN row_char = 'G'                THEN '31111111-1111-4111-8111-111111111103'::UUID
                    ELSE                                    '31111111-1111-4111-8111-111111111105'::UUID
                END
            ELSE
                CASE
                    WHEN row_char IN ('A','B','C','D') THEN '31111111-1111-4111-8111-111111111101'::UUID
                    WHEN row_char IN ('E','F','G','H') THEN '31111111-1111-4111-8111-111111111102'::UUID
                    WHEN row_char = 'I'                THEN '31111111-1111-4111-8111-111111111103'::UUID
                    ELSE                                    '31111111-1111-4111-8111-111111111104'::UUID
                END
        END AS seat_type_id,
        CASE
            WHEN ur.room_type = 'imax'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B','C')     THEN 'Ghế thường'
                    WHEN row_char IN ('D','E','F','G') THEN 'Ghế VIP'
                    WHEN row_char IN ('H','I')         THEN 'Ghế VIP Gold'
                    WHEN row_char IN ('J','K')         THEN 'Ghế Deluxe'
                    ELSE                                    'Ghế đôi Sweetbox'
                END
            WHEN ur.room_type = '4dx'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B')         THEN 'Ghế thường'
                    WHEN row_char IN ('C','D','E','F') THEN 'Ghế VIP'
                    WHEN row_char = 'G'                THEN 'Ghế VIP Gold'
                    ELSE                                    'Ghế Deluxe'
                END
            ELSE
                CASE
                    WHEN row_char IN ('A','B','C','D') THEN 'Ghế thường'
                    WHEN row_char IN ('E','F','G','H') THEN 'Ghế VIP'
                    WHEN row_char = 'I'                THEN 'Ghế VIP Gold'
                    ELSE                                    'Ghế đôi Sweetbox'
                END
        END AS seat_type_name
    FROM rooms_with_seq ur
    CROSS JOIN LATERAL unnest(
        CASE
            WHEN ur.room_type = 'imax'::public.room_room_type_enum
                THEN ARRAY['A','B','C','D','E','F','G','H','I','J','K','L']
            ELSE     ARRAY['A','B','C','D','E','F','G','H','I','J']
        END
    ) AS row_char
    CROSS JOIN LATERAL generate_series(
        1,
        CASE
            WHEN ur.room_type = 'imax'::public.room_room_type_enum THEN 12
            ELSE 10
        END
    ) AS col_num
)
INSERT INTO public.seat (id, room_id, seat_type_id, "row", col)
SELECT
    sl.seat_id,
    sl.room_id,
    st.id,
    sl.seat_row,
    sl.seat_col
FROM seat_layout sl
INNER JOIN public.seat_type st
    ON (st.id = sl.seat_type_id OR lower(trim(st.name)) = lower(trim(sl.seat_type_name)))
   AND st.deleted_at IS NULL
ON CONFLICT (room_id, "row", col) DO UPDATE SET
    seat_type_id = EXCLUDED.seat_type_id,
    updated_at   = now(),
    deleted_at   = NULL;



-- 4. ĐỒNG BỘ LẠI THUỘC TÍNH DẪN XUẤT (CHỈ TÍNH BẢN GHI CHƯA XÓA MỀM)
--    room.total_seats -> cinema.total_rooms & cinema.total_capacity


UPDATE public.room r
SET total_seats = (
        SELECT COUNT(*)
        FROM public.seat s
        WHERE s.room_id    = r.id
          AND s.deleted_at IS NULL
    ),
    updated_at = now()
WHERE r.deleted_at IS NULL;

UPDATE public.cinema c
SET total_rooms = (
        SELECT COUNT(*)
        FROM public.room r
        WHERE r.cinema_id  = c.id
          AND r.deleted_at IS NULL
    ),
    total_capacity = COALESCE((
        SELECT SUM(r.total_seats)
        FROM public.room r
        WHERE r.cinema_id  = c.id
          AND r.deleted_at IS NULL
    ), 0),
    updated_at = now()
WHERE c.deleted_at IS NULL;

COMMIT;