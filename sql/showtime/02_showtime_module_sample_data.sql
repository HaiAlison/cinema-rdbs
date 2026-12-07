-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 02_showtime_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 (>= 5 dòng dữ liệu mẫu có ý nghĩa)
--
-- Điều kiện: đã có dữ liệu movie, room, seat, users (chạy `npm run seed` và/hoặc
-- sample data của các module khác trước). Script lấy movie/room có sẵn, nên
-- không phụ thuộc UUID cố định của module khác.
-- Chạy được nhiều lần (ON CONFLICT DO NOTHING).
-- =============================================================================

DO $$
DECLARE
    v_movies   UUID[];
    v_rooms    UUID[];
    v_nm       INT;
    v_nr       INT;
    v_user     UUID;
    k          INT;
    v_movie    UUID;
    v_room     UUID;
    v_dur      INT;
    v_start    TIMESTAMPTZ;
    v_lang     TEXT;
    v_sub      showtime_subtitle_type_enum;
    v_status   showtime_status_enum;
    v_price    NUMERIC;
    v_st_id    UUID;
    v_bk_id    UUID;
    v_seat     RECORD;
    n          INT;
    v_bk_cfg   INT[][] := ARRAY[[1,2,1],[2,3,1],[3,1,0]];  -- {showtime thứ, số ghế, 1=confirmed/0=pending}
    i          INT;
BEGIN
    SELECT array_agg(id ORDER BY id) INTO v_movies
    FROM (
        SELECT id
        FROM movie
        WHERE deleted_at IS NULL
          AND status = 'now_showing'
          AND release_date <= DATE '2026-12-01'
        ORDER BY id
        LIMIT 5
    ) t;
    SELECT array_agg(id ORDER BY id) INTO v_rooms
    FROM (SELECT id FROM room WHERE deleted_at IS NULL ORDER BY id LIMIT 4) t;

    IF v_movies IS NULL OR v_rooms IS NULL THEN
        RAISE EXCEPTION 'Chưa có dữ liệu movie/room. Hãy chạy sample data của Module Movie và Cinema/Room/Seat trước file này.';
    END IF;
    v_nm := array_length(v_movies, 1);
    v_nr := array_length(v_rooms, 1);

    -- 10 suất chiếu: 6 suất đầu từ 01/12/2026..03/12/2026, 4 suất sau ở tương lai (từ CURRENT_DATE + 2)
    FOR k IN 1..10 LOOP
        v_movie := v_movies[1 + (k - 1) % v_nm];
        v_room  := v_rooms[1 + (k - 1) % v_nr];
        SELECT LEAST(duration_minutes, 285) INTO v_dur FROM movie WHERE id = v_movie;
        v_start := (
            CASE
                WHEN k <= 6 THEN DATE '2026-12-01' + ((k - 1) / 2)
                ELSE (CURRENT_DATE + 2 + ((k - 7) / 2))
            END
            + TIME '10:00' + ((k - 1) % 2) * INTERVAL '5 hours'
        ) AT TIME ZONE 'Asia/Ho_Chi_Minh';
        IF k % 3 = 0 THEN v_lang := 'en'; v_sub := 'subtitled';
        ELSIF k % 3 = 1 THEN v_lang := 'vi'; v_sub := NULL;
        ELSE v_lang := 'ko'; v_sub := 'subtitled';
        END IF;
        v_status := CASE WHEN k = 10 THEN 'cancelled' WHEN k <= 6 THEN 'open' ELSE 'upcoming' END;
        v_price  := 75000 + (k % 4) * 15000;

        INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, subtitle_type,
                              status, base_price, is_active)
        VALUES (('a0000000-0000-0000-0000-' || lpad(k::TEXT, 12, '0'))::UUID,
                v_movie, v_room, v_start, v_start + v_dur * INTERVAL '1 minute',
                v_lang, v_sub, v_status, v_price, TRUE)
        ON CONFLICT (id) DO NOTHING;
    END LOOP;

    -- Đơn đặt vé mẫu cho 3 suất đầu (để demo ghế trống / doanh thu)
    SELECT id INTO v_user FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    IF v_user IS NULL THEN
        RAISE NOTICE 'Chưa có users: bỏ qua booking mẫu.';
    ELSE
        FOR i IN 1..3 LOOP
            v_st_id := ('a0000000-0000-0000-0000-' || lpad(v_bk_cfg[i][1]::TEXT, 12, '0'))::UUID;
            v_bk_id := ('b0000000-0000-0000-0000-' || lpad(i::TEXT, 12, '0'))::UUID;
            SELECT base_price, room_id INTO v_price, v_room FROM showtime WHERE id = v_st_id;

            INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, combo_total,
                                 discount_amount, final_amount, status, confirmed_at)
            VALUES (v_bk_id, 'BK-ST-' || lpad(i::TEXT, 4, '0'), v_user, v_st_id,
                    v_bk_cfg[i][2] * v_price, 0, 0, v_bk_cfg[i][2] * v_price,
                    CASE WHEN v_bk_cfg[i][3] = 1 THEN 'confirmed' ELSE 'pending' END::booking_status_enum,
                    CASE WHEN v_bk_cfg[i][3] = 1 THEN now() END)
            ON CONFLICT (id) DO NOTHING;

            n := 0;
            FOR v_seat IN
                SELECT s.id, s."row" || s."col" AS label, st.code::TEXT AS seat_type
                FROM seat s JOIN seat_type st ON st.id = s.seat_type_id
                WHERE s.room_id = v_room AND s.deleted_at IS NULL
                ORDER BY s."row", s."col"::INT LIMIT v_bk_cfg[i][2]
            LOOP
                n := n + 1;
                INSERT INTO booking_detail (id, booking_id, ticket_no, seat_id, seat_label, seat_type, price, status, qrcode)
                VALUES (('d0000000-0000-0000-0000-' || lpad((i * 10 + n)::TEXT, 12, '0'))::UUID,
                        v_bk_id, n, v_seat.id, v_seat.label, v_seat.seat_type, v_price, 'active',
                        'QR-BK-ST-' || lpad(i::TEXT, 4, '0') || '-' || n)
                ON CONFLICT (id) DO NOTHING;
            END LOOP;
        END LOOP;
    END IF;
END;
$$;

-- Khởi tạo available_seats cho mọi suất (về sau trigger ở file 04 tự duy trì)
-- available_seats = số ghế của phòng - số vé còn hiệu lực
UPDATE "showtime" s
SET "available_seats" = GREATEST(
        (SELECT COUNT(*)::INT FROM "seat" st WHERE st."room_id" = s."room_id" AND st."deleted_at" IS NULL)
        - (SELECT COUNT(*)::INT FROM "booking_detail" bd JOIN "booking" b ON b."id" = bd."booking_id"
           WHERE b."showtime_id" = s."id" AND bd."status" IN ('active', 'used')
             AND b."status" IN ('pending', 'confirmed') AND bd."deleted_at" IS NULL AND b."deleted_at" IS NULL),
        0);

-- Kiểm tra nhanh
SELECT s.id, m.title AS movie, r.name AS room, s.start_time, s.status, s.base_price, s.available_seats
FROM showtime s JOIN movie m ON m.id = s.movie_id JOIN room r ON r.id = s.room_id
WHERE s.id::TEXT LIKE 'a0000000%' ORDER BY s.start_time;
