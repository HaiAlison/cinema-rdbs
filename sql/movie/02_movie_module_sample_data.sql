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

-- 2. Bang MOVIE (22 phim: 8 phim goc + 10 phim bom tan + 3 phim bo sung + Spider-Man: Beyond the Spider-Verse)
INSERT INTO public.movie (
    id, title, description, duration_minutes, age_rating, original_language,
    director, poster_url, trailer_url, status, release_date, end_date
)
VALUES
    -- === 8 PHIM GOC (GIU NGUYEN UUID DE DONG BO SHOWTIME & BOOKING) ===
    (
        '22222222-2222-4222-8222-222222222201',
        'Dune: Hành Tinh Cát - Phần 2',
        'Paul Atreides hợp nhất với người Fremen trên hành trình trả thù những kẻ hủy diệt gia tộc mình.',
        166, 'T16', 'en', 'Denis Villeneuve',
        'https://media.themoviedb.org/t/p/w220_and_h330_face/1pdfLvkbY9ohJlCjQH2CZjjYVvJ.jpg',
        'https://www.youtube.com/watch?v=Way9Dexny3w',
        'now_showing', DATE '2026-03-01', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222202',
        'Conan Movie 27: Ngôi Sao 5 Cánh 1 Triệu Đô',
        'Kaito Kid gửi thư tuyên chiến tại Hakodate và vướng vào bí ẩn thanh kiếm cổ của nhà Hijikata.',
        111, 'K', 'ja', 'Chika Nagaoka',
        'https://image.tmdb.org/t/p/original/ctboIRYQHYJMge6M6fgcwrhREsj.jpg',
        'https://www.youtube.com/watch?v=NwnQI9izPFc',
        'now_showing', DATE '2026-08-02', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222203',
        'Mai',
        'Câu chuyện tình yêu nhiều trắc trở giữa Mai và Dương giữa lòng Sài Gòn nhiều định kiến.',
        131, 'T18', 'vi', 'Trấn Thành',
        'https://image.tmdb.org/t/p/original/twAsodio1yr2grSVeRyuVQ3mYQF.jpg',
        'https://www.youtube.com/watch?v=HXWRTGbhb4U',
        'now_showing', DATE '2026-02-10', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222204',
        'Inside Out 2: Những Mảnh Ghép Cảm Xúc 2',
        'Riley bước vào tuổi dậy thì và trung tâm cảm xúc đón chào thêm Lo Âu cùng nhiều cảm xúc mới.',
        96, 'P', 'en', 'Kelsey Mann',
        'https://image.tmdb.org/t/p/original/vpnVM9B6NMmQpWeZvzLvDESb2QY.jpg',
        'https://www.youtube.com/watch?v=LEjhY15eCx0',
        'now_showing', DATE '2026-06-14', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222205',
        'Exhuma: Quật Mộ Trùng Ma',
        'Nhóm pháp sư và thầy phong thủy Hàn Quốc mở khóa ngôi mộ cổ bị nguyền rủa của một gia tộc giàu có.',
        134, 'T16', 'ko', 'Jang Jae-hyun',
        'https://image.tmdb.org/t/p/original/pQYHouPsDw32FhDLr7E3jmw0WTk.jpg',
        'https://www.youtube.com/watch?v=j_6_wLF1pDg',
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
    (
        '22222222-2222-4222-8222-222222222207',
        'Dune: Hành Tinh Cát',
        'Paul Atreides cùng gia tộc Atreides tiếp quản hành tinh sa mạc Arrakis và bị cuốn vào âm mưu phản bội.',
        155, 'T13', 'en', 'Denis Villeneuve',
        'https://image.tmdb.org/t/p/original/v1tRXZ4JtD2Iv6fjkPvT4GiwslV.jpg',
        'https://www.youtube.com/watch?v=n9xhJrPXop4',
        'ended', DATE '2021-10-22', DATE '2021-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222208',
        'Inside Out: Những Mảnh Ghép Cảm Xúc',
        'Năm cảm xúc Vui, Buồn, Giận, Sợ, Chán điều khiển tâm trí cô bé Riley khi gia đình chuyển tới San Francisco.',
        95, 'P', 'en', 'Pete Docter',
        'https://image.tmdb.org/t/p/original/2H1TmgdfNtsKlU9jKdeNyYL5y8T.jpg',
        'https://www.youtube.com/watch?v=yRUAzGQ3nSY',
        'ended', DATE '2015-06-19', DATE '2015-09-30'
    ),

    -- === 10 PHIM BOM TAN BO SUNG (2025 - 2027) ===
    (
        '22222222-2222-4222-8222-222222222209',
        'Avengers: Doomsday',
        'Khi đa vũ trụ đứng trước bờ vực sụp đổ do va chạm thực tại, các nhóm anh hùng gồm Avengers, Fantastic Four và X-Men buộc phải hợp lực đối đầu Doctor Doom.',
        180, 'T13', 'en', 'Joe Russo, Anthony Russo',
        'https://image.tmdb.org/t/p/original/3DSrNTHvf7Kiaz6yCqx1665pm9T.jpg',
        'https://www.youtube.com/watch?v=Wb8Tq_HD4E8',
        'coming_soon', DATE '2026-12-18', DATE '2027-02-28'
    ),
    (
        '22222222-2222-4222-8222-222222222210',
        'Dune: Part Three',
        'Mười hai năm sau khi lên ngôi Hoàng đế, Paul Atreides đối mặt với âm mưu lật đổ từ các thế lực vũ trụ và cái giá khủng khiếp của cuộc thánh chiến.',
        168, 'T16', 'en', 'Denis Villeneuve',
        'https://image.tmdb.org/t/p/original/d43fvHQsIMa4kpyhKXw0haEJIvI.jpg',
        'https://www.youtube.com/watch?v=uJqaGLmZpGo',
        'coming_soon', DATE '2027-03-12', DATE '2027-05-31'
    ),
    (
        '22222222-2222-4222-8222-222222222211',
        'The Odyssey',
        'Hành trình sử thi kéo dài mười năm đầy hiểm nguy của vị anh hùng Odysseus trên đường trở về quê hương Ithaca sau cuộc chiến thành Troy.',
        165, 'T16', 'en', 'Christopher Nolan',
        'https://image.tmdb.org/t/p/original/5rhTDKUhPYvpdQIijFIs5VoWsON.jpg',
        'https://www.youtube.com/watch?v=f_bKjZeJBBI',
        'now_showing', DATE '2026-07-17', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222212',
        'Spider-Man: Brand New Day',
        'Sau khi cả thế giới quên đi danh tính thật, Peter Parker bắt đầu chương mới đầy thử thách khi bảo vệ New York trước một liên minh phản diện mới.',
        148, 'T13', 'en', 'Destin Daniel Cretton',
        'https://image.tmdb.org/t/p/original/bjiS5ipwxb9JFy3XRRN4OAilSeX.jpg',
        'https://www.youtube.com/watch?v=daXaTug8rL4',
        'now_showing', DATE '2026-07-31', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222213',
        'Toy Story 5',
        'Woody, Buzz Lightyear và nhóm đồ chơi đối mặt với thử thách lớn nhất thời hiện đại khi trẻ em ngày càng bị cuốn hút bởi thiết bị công nghệ.',
        104, 'P', 'en', 'Andrew Stanton',
        'https://image.tmdb.org/t/p/original/sfQtVlIHljToOwYjhe21KPGzZWK.jpg',
        'https://www.youtube.com/watch?v=c51ND9Hdbw0',
        'now_showing', DATE '2026-06-19', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222214',
        'Supergirl: Woman of Tomorrow',
        'Kara Zor-El cùng chú chó Krypto đồng hành với một cô gái ngoài hành tinh trên chuyến du hành liên ngân hà truy tìm công lý.',
        132, 'T13', 'en', 'Craig Gillespie',
        'https://image.tmdb.org/t/p/original/uhzRnTW4DM13UQBvZP3eVNzQTuz.jpg',
        'https://www.youtube.com/watch?v=s1-pfiVMKAs',
        'now_showing', DATE '2026-06-26', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222215',
        'Avatar: Fire and Ash',
        'Gia đình Jake Sully và Neytiri tiếp tục bảo vệ Pandora trước sự xuất hiện của tộc người Tro hung hãn sống tại vùng núi lửa.',
        192, 'T13', 'en', 'James Cameron',
        'https://image.tmdb.org/t/p/original/avatar_fire_and_ash_poster.jpg',
        'https://www.youtube.com/watch?v=avatar_fire_and_ash',
        'ended', DATE '2025-12-19', DATE '2026-03-31'
    ),
    (
        '22222222-2222-4222-8222-222222222216',
        'Zootopia 2',
        'Cặp đôi cảnh sát Judy Hopps và Nick Wilde lần theo dấu vết của một loài bò sát bí ẩn gây náo loạn khắp thành phố động vật Zootopia.',
        108, 'P', 'en', 'Jared Bush, Byron Howard',
        'https://image.tmdb.org/t/p/original/zootopia_2_poster.jpg',
        'https://www.youtube.com/watch?v=zootopia_2',
        'ended', DATE '2025-11-26', DATE '2026-02-28'
    ),
    (
        '22222222-2222-4222-8222-222222222217',
        'Superman',
        'Clark Kent tìm cách cân bằng giữa di sản Krypton và cuộc sống nhân loại tại Metropolis khi phải đối mặt với âm mưu của Lex Luthor.',
        129, 'T13', 'en', 'James Gunn',
        'https://image.tmdb.org/t/p/original/superman_2025_poster.jpg',
        'https://www.youtube.com/watch?v=superman_2025',
        'ended', DATE '2025-07-11', DATE '2025-10-15'
    ),
    (
        '22222222-2222-4222-8222-222222222218',
        'Thám Tử Kiên: Kỳ Án Không Đầu',
        'Thám tử Kiên được mời tới một ngôi làng vùng núi cổ để điều tra hàng loạt vụ mất tích bí ẩn gắn liền với truyền thuyết ma da.',
        131, 'T16', 'vi', 'Victor Vũ',
        'https://image.tmdb.org/t/p/original/tham_tu_kien_poster.jpg',
        'https://www.youtube.com/watch?v=tham_tu_kien',
        'ended', DATE '2025-04-30', DATE '2025-07-31'
    ),

    -- === 3 PHIM BO SUNG TU HINH CHUP ===
    (
        '22222222-2222-4222-8222-222222222219',
        'Phim Angry Birds 3',
        'Muốn cứu thế gian, phải có gan: Red, Chuck và nhóm bạn lông vũ bước vào chuyến phiêu lưu mới đầy hỗn loạn.',
        98, 'P', 'en', 'John Rice',
        'https://image.tmdb.org/t/p/original/xyml31x5gu23tOMIFJ43XO4aTD6.jpg',
        'https://www.youtube.com/watch?v=FjYzudbOzlY',
        'coming_soon', DATE '2027-01-01', DATE '2027-03-31'
    ),
    (
        '22222222-2222-4222-8222-222222222220',
        'Jumanji: Thế Giới Đảo Chiều',
        'Hai lối chơi chạm trán, một vận tài xoay: nhóm nhân vật bước vào thế giới đảo chiều đầy bất ngờ và tiếng cười.',
        118, 'T13', 'en', 'Jake Kasdan',
        'https://image.tmdb.org/t/p/original/ntjF2gemedf3ZcWzARGt6cuZlnJ.jpg',
        'https://www.youtube.com/watch?v=zuaviLNOtJo',
        'coming_soon', DATE '2026-12-25', DATE '2027-02-28'
    ),
    (
        '22222222-2222-4222-8222-222222222221',
        'Trại Giam Hạnh Phúc',
        'Mỗi người một án, cả đám một nhà: những câu chuyện hài hước, xúc động và tình nghĩa anh em phía sau song sắt.',
        127, 'T16', 'vi', 'Trần Hữu Tấn',
        'https://image.tmdb.org/t/p/original/6SaoAd1pjI19HciHLQjueoLdh9o.jpg',
        'https://www.youtube.com/watch?v=gXfaBKCL9z4',
        'now_showing', DATE '2026-11-20', DATE '2027-01-31'
    ),

    -- === PHIM BO SUNG MOI: SPIDER-MAN: BEYOND THE SPIDER-VERSE ===
    (
        '22222222-2222-4222-8222-222222222222',
        'Spider-Man: Beyond the Spider-Verse',
        'Bị Spider Society của Miguel O''Hara truy đuổi và không thể chắc chắn có thể tin ai, Miles Morales mắc kẹt trong một vũ trụ nơi anh đối mặt với phiên bản Prowler của chính mình.',
        140, 'P', 'en', 'Bob Persichetti, Justin K. Thompson',
        'https://image.tmdb.org/t/p/original/p5vmsLS98qZXWzsHt18O1nDFWxQ.jpg',
        'https://www.youtube.com/watch?v=XfoUcZpzOFg',
        'coming_soon', DATE '2027-06-18', DATE '2027-08-31'
    )
ON CONFLICT (id) DO NOTHING;

-- 2b. Quan he de quy SEQUEL_OF:
--     Dune 2 -> Dune 1, Dune: Part Three -> Dune 2 (chuoi 3 phan), Inside Out 2 -> Inside Out 1
UPDATE public.movie AS m
SET sequel_of_id = v.prequel_id::UUID
FROM (VALUES
    ('22222222-2222-4222-8222-222222222201', '22222222-2222-4222-8222-222222222207'),
    ('22222222-2222-4222-8222-222222222210', '22222222-2222-4222-8222-222222222201'),
    ('22222222-2222-4222-8222-222222222204', '22222222-2222-4222-8222-222222222208')
) AS v (movie_id, prequel_id)
WHERE m.id = v.movie_id::UUID
  AND m.sequel_of_id IS NULL;

-- 3. Bang MOVIE_FORMAT (56 dong lien ket phim - dinh dang chieu)
INSERT INTO public.movie_format (movie_id, format_id)
VALUES
    -- 8 phim goc
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222206', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222207', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222208', '21111111-1111-4111-8111-111111111101'),

    -- 10 phim bom tan bo sung
    ('22222222-2222-4222-8222-222222222209', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222209', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222209', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222209', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222209', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222210', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222210', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222210', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222210', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222211', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222211', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222211', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222212', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222212', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222212', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222212', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222213', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222213', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222214', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222214', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222214', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222215', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222215', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222215', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222215', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222216', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222216', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222217', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222217', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222217', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222218', '21111111-1111-4111-8111-111111111101'),

    -- 3 phim bo sung tu hinh chup
    ('22222222-2222-4222-8222-222222222219', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222219', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222220', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222220', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222220', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222220', '21111111-1111-4111-8111-111111111105'),
    ('22222222-2222-4222-8222-222222222221', '21111111-1111-4111-8111-111111111101'),

    -- Spider-Man: Beyond the Spider-Verse (2D, 3D, IMAX, ScreenX) -> blockbuster
    ('22222222-2222-4222-8222-222222222222', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222222', '21111111-1111-4111-8111-111111111102'),
    ('22222222-2222-4222-8222-222222222222', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222222', '21111111-1111-4111-8111-111111111105')
ON CONFLICT (movie_id, format_id) DO NOTHING;

-- 4. Bang MOVIE_GENRE (48 dong)
INSERT INTO public.movie_genre (movie_id, genre)
VALUES
    -- 8 phim goc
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
    ('22222222-2222-4222-8222-222222222206', 'Nghệ thuật'),
    -- 10 phim bom tan bo sung
    ('22222222-2222-4222-8222-222222222209', 'Hành động'),
    ('22222222-2222-4222-8222-222222222209', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222209', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222210', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222210', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222210', 'Chính kịch'),
    ('22222222-2222-4222-8222-222222222211', 'Sử thi'),
    ('22222222-2222-4222-8222-222222222211', 'Hành động'),
    ('22222222-2222-4222-8222-222222222211', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222212', 'Hành động'),
    ('22222222-2222-4222-8222-222222222212', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222212', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222213', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222213', 'Gia đình'),
    ('22222222-2222-4222-8222-222222222213', 'Hài'),
    ('22222222-2222-4222-8222-222222222214', 'Hành động'),
    ('22222222-2222-4222-8222-222222222214', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222215', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222215', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222215', 'Hành động'),
    ('22222222-2222-4222-8222-222222222216', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222216', 'Hài'),
    ('22222222-2222-4222-8222-222222222216', 'Gia đình'),
    ('22222222-2222-4222-8222-222222222217', 'Hành động'),
    ('22222222-2222-4222-8222-222222222217', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222218', 'Trinh thám'),
    ('22222222-2222-4222-8222-222222222218', 'Kinh dị'),
    ('22222222-2222-4222-8222-222222222218', 'Bí ẩn'),

    -- 3 phim bo sung tu hinh chup
    ('22222222-2222-4222-8222-222222222219', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222220', 'Hài'),
    ('22222222-2222-4222-8222-222222222220', 'Hành động'),
    ('22222222-2222-4222-8222-222222222220', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222221', 'Gia đình'),
    ('22222222-2222-4222-8222-222222222221', 'Hài'),
    ('22222222-2222-4222-8222-222222222221', 'Tâm lý'),

    -- Spider-Man: Beyond the Spider-Verse
    ('22222222-2222-4222-8222-222222222222', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222222', 'Hành động'),
    ('22222222-2222-4222-8222-222222222222', 'Phiêu lưu')
ON CONFLICT (movie_id, genre) DO NOTHING;

-- 5. Bang MOVIE_ACTOR (53 dong)
INSERT INTO public.movie_actor (movie_id, actor)
VALUES
    -- 8 phim goc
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
    ('22222222-2222-4222-8222-222222222206', 'Trần Gia Huy'),
    -- 10 phim bom tan bo sung
    ('22222222-2222-4222-8222-222222222209', 'Robert Downey Jr.'),
    ('22222222-2222-4222-8222-222222222209', 'Chris Hemsworth'),
    ('22222222-2222-4222-8222-222222222209', 'Pedro Pascal'),
    ('22222222-2222-4222-8222-222222222209', 'Vanessa Kirby'),
    ('22222222-2222-4222-8222-222222222210', 'Timothee Chalamet'),
    ('22222222-2222-4222-8222-222222222210', 'Zendaya'),
    ('22222222-2222-4222-8222-222222222210', 'Florence Pugh'),
    ('22222222-2222-4222-8222-222222222211', 'Matt Damon'),
    ('22222222-2222-4222-8222-222222222211', 'Tom Holland'),
    ('22222222-2222-4222-8222-222222222211', 'Anne Hathaway'),
    ('22222222-2222-4222-8222-222222222212', 'Tom Holland'),
    ('22222222-2222-4222-8222-222222222212', 'Zendaya'),
    ('22222222-2222-4222-8222-222222222212', 'Sadie Sink'),
    ('22222222-2222-4222-8222-222222222213', 'Tom Hanks'),
    ('22222222-2222-4222-8222-222222222213', 'Tim Allen'),
    ('22222222-2222-4222-8222-222222222214', 'Milly Alcock'),
    ('22222222-2222-4222-8222-222222222214', 'Matthias Schoenaerts'),
    ('22222222-2222-4222-8222-222222222214', 'Jason Momoa'),
    ('22222222-2222-4222-8222-222222222215', 'Sam Worthington'),
    ('22222222-2222-4222-8222-222222222215', 'Zoe Saldana'),
    ('22222222-2222-4222-8222-222222222215', 'Sigourney Weaver'),
    ('22222222-2222-4222-8222-222222222216', 'Ginnifer Goodwin'),
    ('22222222-2222-4222-8222-222222222216', 'Jason Bateman'),
    ('22222222-2222-4222-8222-222222222216', 'Ke Huy Quan'),
    ('22222222-2222-4222-8222-222222222217', 'David Corenswet'),
    ('22222222-2222-4222-8222-222222222217', 'Rachel Brosnahan'),
    ('22222222-2222-4222-8222-222222222217', 'Nicholas Hoult'),
    ('22222222-2222-4222-8222-222222222218', 'Quốc Huy'),
    ('22222222-2222-4222-8222-222222222218', 'Đinh Ngọc Diệp'),
    ('22222222-2222-4222-8222-222222222218', 'Quốc Anh'),

    -- 3 phim bo sung tu hinh chup
    ('22222222-2222-4222-8222-222222222219', 'Jason Sudeikis'),
    ('22222222-2222-4222-8222-222222222219', 'Josh Gad'),
    ('22222222-2222-4222-8222-222222222220', 'Dwayne Johnson'),
    ('22222222-2222-4222-8222-222222222220', 'Karen Gillan'),
    ('22222222-2222-4222-8222-222222222220', 'Kevin Hart'),
    ('22222222-2222-4222-8222-222222222220', 'Jack Black'),
    ('22222222-2222-4222-8222-222222222221', 'Hứa Vĩ Văn'),
    ('22222222-2222-4222-8222-222222222221', 'Kiều Minh Tuấn'),

    -- Spider-Man: Beyond the Spider-Verse
    ('22222222-2222-4222-8222-222222222222', 'Shameik Moore'),
    ('22222222-2222-4222-8222-222222222222', 'Hailee Steinfeld'),
    ('22222222-2222-4222-8222-222222222222', 'Oscar Isaac'),
    ('22222222-2222-4222-8222-222222222222', 'Brian Tyree Henry'),
    ('22222222-2222-4222-8222-222222222222', 'Jharrel Jerome')
ON CONFLICT (movie_id, actor) DO NOTHING;

-- 6. Bang MOVIE_IMAGE (24 dong)
INSERT INTO public.movie_image (movie_id, image_order, image_url, image_type)
VALUES
    -- 8 phim goc
    ('22222222-2222-4222-8222-222222222201', 1, 'https://www.cgv.vn/media/catalog/dune2_poster.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222201', 2, 'https://www.cgv.vn/media/catalog/dune2_banner.jpg',   'banner'),
    ('22222222-2222-4222-8222-222222222202', 1, 'https://www.cgv.vn/media/catalog/conan27_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222203', 1, 'https://www.cgv.vn/media/catalog/mai_poster.jpg',     'poster'),
    ('22222222-2222-4222-8222-222222222203', 2, 'https://www.cgv.vn/media/catalog/mai_still1.jpg',     'gallery'),
    ('22222222-2222-4222-8222-222222222204', 1, 'https://www.cgv.vn/media/catalog/insideout2_p.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222205', 1, 'https://www.cgv.vn/media/catalog/exhuma_poster.jpg',  'poster'),
    ('22222222-2222-4222-8222-222222222206', 1, 'https://www.cgv.vn/media/catalog/sgmua_poster.jpg',   'poster'),

    -- 10 phim bom tan bo sung
    ('22222222-2222-4222-8222-222222222209', 1, 'https://image.tmdb.org/t/p/original/avengers_doomsday_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222209', 2, 'https://image.tmdb.org/t/p/original/avengers_doomsday_banner.jpg', 'banner'),
    ('22222222-2222-4222-8222-222222222210', 1, 'https://image.tmdb.org/t/p/original/dune_messiah_poster.jpg',      'poster'),
    ('22222222-2222-4222-8222-222222222211', 1, 'https://image.tmdb.org/t/p/original/the_odyssey_2026_poster.jpg',  'poster'),
    ('22222222-2222-4222-8222-222222222212', 1, 'https://image.tmdb.org/t/p/original/spiderman_brand_new_day_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222213', 1, 'https://image.tmdb.org/t/p/original/toy_story_5_poster.jpg',       'poster'),
    ('22222222-2222-4222-8222-222222222214', 1, 'https://image.tmdb.org/t/p/original/supergirl_2026_poster.jpg',    'poster'),
    ('22222222-2222-4222-8222-222222222215', 1, 'https://image.tmdb.org/t/p/original/avatar_fire_and_ash_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222215', 2, 'https://image.tmdb.org/t/p/original/avatar_fire_and_ash_banner.jpg', 'banner'),
    ('22222222-2222-4222-8222-222222222216', 1, 'https://image.tmdb.org/t/p/original/zootopia_2_poster.jpg',        'poster'),
    ('22222222-2222-4222-8222-222222222217', 1, 'https://image.tmdb.org/t/p/original/superman_2025_poster.jpg',     'poster'),
    ('22222222-2222-4222-8222-222222222218', 1, 'https://image.tmdb.org/t/p/original/tham_tu_kien_poster.jpg',      'poster'),

    -- 3 phim bo sung tu hinh chup
    ('22222222-2222-4222-8222-222222222219', 1, 'https://image.tmdb.org/t/p/original/angry_birds_3_poster.jpg',        'poster'),
    ('22222222-2222-4222-8222-222222222220', 1, 'https://image.tmdb.org/t/p/original/jumanji_reverse_world_poster.jpg','poster'),
    ('22222222-2222-4222-8222-222222222221', 1, 'https://image.tmdb.org/t/p/original/trai_giam_hanh_phuc_poster.jpg',  'poster'),

    -- Spider-Man: Beyond the Spider-Verse
    ('22222222-2222-4222-8222-222222222222', 1, 'https://image.tmdb.org/t/p/original/spiderman_beyond_the_spider_verse_poster.jpg', 'poster')
ON CONFLICT (movie_id, image_order) DO NOTHING;