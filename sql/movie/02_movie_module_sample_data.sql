-- =============================================================================
-- BTL2 - MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 02_movie_module_sample_data.sql
-- MUC 1.2: Du lieu mau >= 5 dong/bang cho tat ca 6 bang thuoc Phan he Movie & Format
-- Chay lai nhieu lan an toan (idempotent) nho ON CONFLICT ... DO NOTHING
-- =============================================================================

SET client_encoding = 'UTF8';

-- 1. Bang FORMAT (6 dinh dang chieu)
INSERT INTO public.format (id, format_name, description, surcharge, is_active)
VALUES
    ('21111111-1111-4111-8111-111111111101', '2D Digital',  'Định dạng chiếu 2D tiêu chuẩn', 0.00, TRUE),
    ('21111111-1111-4111-8111-111111111102', '3D Digital',  'Định dạng chiếu 3D sử dụng kính phân cực', 30000.00, TRUE),
    ('21111111-1111-4111-8111-111111111103', 'IMAX Laser',  'Màn hình cong siêu lớn cùng âm thanh vòm IMAX', 55000.00, TRUE),
    ('21111111-1111-4111-8111-111111111104', '4DX Motion',  'Ghế chuyển động kết hợp hiệu ứng môi trường 4D', 70000.00, TRUE),
    ('21111111-1111-4111-8111-111111111105', 'ScreenX 270', 'Màn hình mở rộng 270 độ bao quanh phòng chiếu', 40000.00, TRUE),
    ('21111111-1111-4111-8111-111111111106', '35mm Film',   'Định dạng phim nhựa cũ đã ngừng áp dụng', 20000.00, FALSE)
ON CONFLICT (id) DO NOTHING;

-- 2. Bang MOVIE (8 phim thuc te, trong do 2 phim phan truoc cho SEQUEL_OF)
INSERT INTO public.movie (
    id, title, description, duration_minutes, age_rating, original_language,
    director, poster_url, trailer_url, status, release_date, end_date
)
VALUES
    (
        '22222222-2222-4222-8222-222222222201',
        'Dune: Hành Tinh Cát - Phần 2',
        'Paul Atreides hợp nhất với người Fremen trên hành trình trả thù những kẻ hủy diệt gia tộc mình.',
        166, 'T16', 'en', 'Denis Villeneuve',
        'https://www.cgv.vn/media/catalog/dune2.jpg',
        'https://www.youtube.com/watch?v=Way9Dexny3w',
        'now_showing', DATE '2026-03-01', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222202',
        'Conan Movie 27: Ngôi Sao 5 Cánh 1 Triệu Đô',
        'Kaito Kid gửi thư tuyên chiến tại Hakodate và vướng vào bí ẩn thanh kiếm cổ của nhà Hijikata.',
        111, 'K', 'ja', 'Chika Nagaoka',
        'https://www.cgv.vn/media/catalog/conan27.jpg',
        'https://www.youtube.com/watch?v=conan27',
        'now_showing', DATE '2026-08-02', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222203',
        'Mai',
        'Câu chuyện tình yêu nhiều trắc trở giữa Mai và Dương giữa lòng Sài Gòn nhiều định kiến.',
        131, 'T18', 'vi', 'Trấn Thành',
        'https://www.cgv.vn/media/catalog/mai.jpg',
        'https://www.youtube.com/watch?v=mai_trailer',
        'now_showing', DATE '2026-02-10', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222204',
        'Inside Out 2: Những Mảnh Ghép Cảm Xúc 2',
        'Riley bước vào tuổi dậy thì và trung tâm cảm xúc đón chào thêm Lo Âu cùng nhiều cảm xúc mới.',
        96, 'P', 'en', 'Kelsey Mann',
        'https://www.cgv.vn/media/catalog/insideout2.jpg',
        'https://www.youtube.com/watch?v=LEjhY15eCx0',
        'now_showing', DATE '2026-06-14', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222205',
        'Exhuma: Quật Mộ Trùng Ma',
        'Nhóm pháp sư và thầy phong thủy Hàn Quốc mở khóa ngôi mộ cổ bị nguyền rủa của một gia tộc giàu có.',
        134, 'T16', 'ko', 'Jang Jae-hyun',
        'https://www.cgv.vn/media/catalog/exhuma.jpg',
        'https://www.youtube.com/watch?v=exhuma_trailer',
        'ended', DATE '2026-03-15', DATE '2026-06-30'
    ),
    (
        '22222222-2222-4222-8222-222222222206',
        'Phim Ngắn Độc Lập: Sài Gòn Mưa',
        'Phim ngắn nghệ thuật kể về một buổi chiều mưa tại quận 10 TP.HCM.',
        35, 'P', 'vi', 'Nguyễn Minh Khôi',
        'https://www.cgv.vn/media/catalog/sgmua.jpg',
        'https://www.youtube.com/watch?v=sgmua',
        'coming_soon', DATE '2026-12-20', DATE '2027-01-31'
    ),
    -- 2 phim phan truoc (da ngung chieu) de minh hoa quan he de quy SEQUEL_OF
    (
        '22222222-2222-4222-8222-222222222207',
        'Dune: Hành Tinh Cát',
        'Paul Atreides cùng gia tộc Atreides tiếp quản hành tinh sa mạc Arrakis và bị cuốn vào âm mưu phản bội.',
        155, 'T13', 'en', 'Denis Villeneuve',
        'https://www.cgv.vn/media/catalog/dune1.jpg',
        'https://www.youtube.com/watch?v=n9xhJrPXop4',
        'ended', DATE '2021-10-22', DATE '2021-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222208',
        'Inside Out: Những Mảnh Ghép Cảm Xúc',
        'Năm cảm xúc Vui, Buồn, Giận, Sợ, Chán điều khiển tâm trí cô bé Riley khi gia đình chuyển tới San Francisco.',
        95, 'P', 'en', 'Pete Docter',
        'https://www.cgv.vn/media/catalog/insideout1.jpg',
        'https://www.youtube.com/watch?v=yRUAzGQ3nSY',
        'ended', DATE '2015-06-19', DATE '2015-09-30'
    )
ON CONFLICT (id) DO NOTHING;

-- 2b. Quan he de quy SEQUEL_OF: Dune 2 -> Dune, Inside Out 2 -> Inside Out
--     (chay sau khi ca hai phim da ton tai; trg_validate_movie_sequel kiem tra thu tu khoi chieu)
UPDATE public.movie AS m
SET sequel_of_id = v.prequel_id::UUID
FROM (VALUES
    ('22222222-2222-4222-8222-222222222201', '22222222-2222-4222-8222-222222222207'),
    ('22222222-2222-4222-8222-222222222204', '22222222-2222-4222-8222-222222222208')
) AS v (movie_id, prequel_id)
WHERE m.id = v.movie_id::UUID
  AND m.sequel_of_id IS NULL;

-- 3. Bang MOVIE_FORMAT (14 dong lien ket phim - dinh dang chieu)
INSERT INTO public.movie_format (movie_id, format_id)
VALUES
    -- Dune 2: 2D, IMAX, 4DX, ScreenX -> 4 dinh dang, max 70000 -> blockbuster
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111105'),
    -- Conan 27: 2D, 4DX -> 2 dinh dang, max 70000 -> blockbuster
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111104'),
    -- Mai: 2D -> 1 dinh dang, max 0 -> standard
    ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111101'),
    -- Inside Out 2: 2D, 3D -> 2 dinh dang, max 30000 -> featured
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111102'),
    -- Exhuma: 2D, ScreenX -> 2 dinh dang, max 40000 -> featured
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111105'),
    -- Phim ngan 35 phut: chi 2D -> 1 dinh dang, max 0 -> standard
    ('22222222-2222-4222-8222-222222222206', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222207', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222208', '21111111-1111-4111-8111-111111111101')
ON CONFLICT (movie_id, format_id) DO NOTHING;

-- 4. Bang MOVIE_GENRE (12 dong)
INSERT INTO public.movie_genre (movie_id, genre)
VALUES
    ('22222222-2222-4222-8222-222222222201', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222201', 'Hành động'),
    ('22222222-2222-4222-8222-222222222201', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222202', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222202', 'Trinh thám'),
    ('22222222-2222-4222-8222-222222222203', 'Tâm lý'),
    ('22222222-2222-4222-8222-222222222203', 'Tình cảm'),
    ('22222222-2222-4222-8222-222222222204', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222204', 'Gia đình'),
    ('22222222-2222-4222-8222-222222222205', 'Kinh dị'),
    ('22222222-2222-4222-8222-222222222205', 'Bí ẩn'),
    ('22222222-2222-4222-8222-222222222206', 'Nghệ thuật')
ON CONFLICT (movie_id, genre) DO NOTHING;

-- 5. Bang MOVIE_ACTOR (12 dong)
INSERT INTO public.movie_actor (movie_id, actor)
VALUES
    ('22222222-2222-4222-8222-222222222201', 'Timothee Chalamet'),
    ('22222222-2222-4222-8222-222222222201', 'Zendaya'),
    ('22222222-2222-4222-8222-222222222202', 'Minami Takayama'),
    ('22222222-2222-4222-8222-222222222202', 'Wakana Yamazaki'),
    ('22222222-2222-4222-8222-222222222203', 'Phương Anh Đào'),
    ('22222222-2222-4222-8222-222222222203', 'Tuấn Trần'),
    ('22222222-2222-4222-8222-222222222204', 'Amy Poehler'),
    ('22222222-2222-4222-8222-222222222204', 'Maya Hawke'),
    ('22222222-2222-4222-8222-222222222205', 'Choi Min-sik'),
    ('22222222-2222-4222-8222-222222222205', 'Kim Go-eun'),
    ('22222222-2222-4222-8222-222222222206', 'Lê Thanh Tú'),
    ('22222222-2222-4222-8222-222222222206', 'Trần Gia Huy')
ON CONFLICT (movie_id, actor) DO NOTHING;

-- 6. Bang MOVIE_IMAGE (8 dong)
INSERT INTO public.movie_image (movie_id, image_order, image_url, image_type)
VALUES
    ('22222222-2222-4222-8222-222222222201', 1, 'https://www.cgv.vn/media/catalog/dune2_poster.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222201', 2, 'https://www.cgv.vn/media/catalog/dune2_banner.jpg',   'banner'),
    ('22222222-2222-4222-8222-222222222202', 1, 'https://www.cgv.vn/media/catalog/conan27_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222203', 1, 'https://www.cgv.vn/media/catalog/mai_poster.jpg',     'poster'),
    ('22222222-2222-4222-8222-222222222203', 2, 'https://www.cgv.vn/media/catalog/mai_still1.jpg',     'gallery'),
    ('22222222-2222-4222-8222-222222222204', 1, 'https://www.cgv.vn/media/catalog/insideout2_p.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222205', 1, 'https://www.cgv.vn/media/catalog/exhuma_poster.jpg',  'poster'),
    ('22222222-2222-4222-8222-222222222206', 1, 'https://www.cgv.vn/media/catalog/sgmua_poster.jpg',   'poster')
ON CONFLICT (movie_id, image_order) DO NOTHING;
