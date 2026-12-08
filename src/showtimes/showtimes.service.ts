import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { ShowtimeEntity } from '../entities/showtime.entity';
import { DEFAULT_LIMIT_NUMBER, DEFAULT_PAGE_NUMBER } from '../utils/common/constant';
import { PaginationResponse } from '../utils/common/interface';
import {
  CreateShowtimeProcedureDto,
  FreeSlotQueryDto,
  SearchShowtimeDto,
  SHOWTIME_SORT_FIELDS,
  StatByMovieDto,
  UpdateShowtimeProcedureDto,
} from './dto/showtime-procedure.dto';
import { cleanObject } from '@/utils/common/handle';

@Injectable()
export class ShowtimesService {
  private readonly logger = new Logger(ShowtimesService.name);

  constructor(
    @InjectRepository(ShowtimeEntity)
    private readonly showtimeRepository: Repository<ShowtimeEntity>,
  ) {}

  /**
   * Lỗi RAISE EXCEPTION trong DB được trả nguyên văn cho client (thông báo cụ thể),
   * kèm mã HTTP phù hợp:
   *   400 - dữ liệu nhập sai (lỗi nhập liệu, sai kiểu dữ liệu, vi phạm CHECK / NOT NULL)
   *   404 - không tìm thấy bản ghi (suất chiếu không tồn tại / đã bị xóa)
   *   409 - xung đột nghiệp vụ (trùng lịch phòng, suất đã có vé, không được xóa...)
   * @param missingRefAsBadRequest true khi thêm/sửa: id phim/phòng không tồn tại là lỗi nhập liệu (400), không phải 404.
   */
  private fail(proc: string, error: any, missingRefAsBadRequest = false): never {
    const message: string = error?.message ?? `Lỗi khi gọi ${proc}`;
    const code: string | undefined = error?.code ?? error?.driverError?.code;
    this.logger.error(`Lỗi ${proc}: ${message}`);

    // Mã lỗi chuẩn của PostgreSQL
    if (code && ['22P02', '22007', '22003', '23502', '23514'].includes(code)) {
      throw new BadRequestException(message);
    }
    if (code && ['23503', '23505'].includes(code)) {
      throw new ConflictException(message);
    }
    // Lỗi do RAISE EXCEPTION (mã P0001): phân loại theo nội dung thông báo
    if (/^Lỗi nhập liệu/i.test(message)) {
      throw new BadRequestException(message);
    }
    if (/không tồn tại|đã bị xóa/i.test(message)) {
      if (missingRefAsBadRequest) throw new BadRequestException(message);
      throw new NotFoundException(message);
    }
    throw new ConflictException(message);
  }

  // ===========================================================================
  // BTL2 MỤC 2.1 & 3.1: GỌI STORED PROCEDURES INSERT / UPDATE / DELETE
  // ===========================================================================

  async createViaProcedure(dto: CreateShowtimeProcedureDto): Promise<{ message: string; id: string }> {
    try {
      const rows = await this.showtimeRepository.query(
        `CALL sp_insert_showtime($1::uuid, $2::uuid, $3::timestamptz, $4::timestamptz,
                                 $5::text, $6::text, $7::numeric, $8::text, NULL::uuid, $9::uuid)`,
        [
          dto.movie_id,
          dto.room_id,
          dto.start_time,
          dto.end_time ?? null,
          dto.language ?? 'vi',
          dto.subtitle_type ?? null,
          dto.base_price ?? 90000,
          dto.status ?? 'upcoming',
          dto.format_id ?? null,
        ],
      );
      const id = rows?.[0]?.p_new_id ?? rows?.p_new_id ?? null;
      return { message: 'Tạo suất chiếu thành công qua Stored Procedure', id };
    } catch (error) {
      this.fail('sp_insert_showtime', error, true);
    }
  }

  async updateViaProcedure(id: string, dto: UpdateShowtimeProcedureDto): Promise<{ message: string }> {
    try {
      await this.showtimeRepository.query(
        `CALL sp_update_showtime($1::uuid, $2::uuid, $3::uuid, $4::timestamptz, $5::timestamptz,
                                 $6::text, $7::text, $8::numeric, $9::text, $10::boolean, $11::uuid)`,
        [
          id,
          dto.movie_id,
          dto.room_id,
          dto.start_time,
          dto.end_time,
          dto.language,
          dto.subtitle_type ?? null,
          dto.base_price,
          dto.status,
          dto.is_active ?? true,
          dto.format_id ?? null,
        ],
      );
      return { message: `Cập nhật suất chiếu ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.fail('sp_update_showtime', error, true);
    }
  }

  async deleteViaProcedure(id: string): Promise<{ message: string }> {
    try {
      await this.showtimeRepository.query(`CALL sp_delete_showtime($1::uuid)`, [id]);
      return { message: `Xóa suất chiếu ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.fail('sp_delete_showtime', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.3 & 3.2: GỌI STORED PROCEDURES TRUY VẤN DỮ LIỆU
  // ===========================================================================

  /**
   * Gọi một PROCEDURE trả kết quả qua INOUT REFCURSOR: CALL rồi FETCH ALL trong cùng
   * transaction (cursor chỉ sống tới khi transaction kết thúc).
   */
  private async callRefCursorProcedure(
    sql: string,
    params: unknown[],
    cursorName: string,
  ): Promise<any[]> {
    return this.showtimeRepository.manager.transaction(async (manager) => {
      await manager.query(sql, params);
      return manager.query(`FETCH ALL FROM "${cursorName}"`);
    });
  }

  async searchViaProcedure(q: SearchShowtimeDto): Promise<PaginationResponse<any>> {
    // Lọc + sắp xếp nằm trong sp_search_showtimes; ở đây chỉ chia trang.
    const sortBy = SHOWTIME_SORT_FIELDS.includes(q.sort_by as any) ? q.sort_by : 'start_time';
    const sortDir = q.sort_dir === 'DESC' ? 'DESC' : 'ASC';
    const offset = q.offset && q.offset >= 1 ? q.offset : DEFAULT_PAGE_NUMBER;
    const limit = q.limit && q.limit >= 1 ? q.limit : DEFAULT_LIMIT_NUMBER;
    const skip = (offset - 1) * limit;
    const dto = cleanObject(q);
    try {
      const rows = await this.callRefCursorProcedure(
        `CALL sp_search_showtimes($1::text, $2::uuid, $3::uuid, $4::timestamptz,
                                  $5::timestamptz, $6::text, $7::numeric,
                                  $8::text, $9::text, 'cur_search_showtimes')`,
        [
          dto.search,
          dto.cinema_id,
          dto.room_id,
          dto.from,
          dto.to,
          dto.status,
          q.max_price ?? null,
          sortBy,
          sortDir,
        ],
        'cur_search_showtimes',
      );
      const totalItems = rows.length;
      return {
        results: rows.slice(skip, skip + limit),
        offset,
        limit,
        totalItems,
        totalPages: Math.ceil(totalItems / limit),
      };
    } catch (error) {
      this.fail('sp_search_showtimes', error);
    }
  }

  async statByMovieViaProcedure(q: StatByMovieDto): Promise<any[]> {
    try {
      const rows = await this.callRefCursorProcedure(
        `CALL sp_stat_showtimes_by_movie($1::timestamptz, $2::timestamptz, $3::uuid, $4::int, $5::numeric,
                                         'cur_stat_showtimes_by_movie')`,
        [q.from ?? null, q.to ?? null, q.cinema_id ?? null, q.min_showtimes ?? 1, q.min_revenue ?? 0],
        'cur_stat_showtimes_by_movie',
      );
      // COUNT/SUM trả về chuỗi (bigint/numeric) -> đổi sang số cho client
      return rows.map((r: any) => ({
        ...r,
        total_showtimes: Number(r.total_showtimes),
        tickets_sold: Number(r.tickets_sold),
        revenue: Number(r.revenue),
      }));
    } catch (error) {
      this.fail('sp_stat_showtimes_by_movie', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.4 & 3.3: GỌI FUNCTIONS (CURSOR + LOOP + IF)
  // ===========================================================================

  async revenueViaFunction(id: string, includePending = false): Promise<{ showtime_id: string; revenue: number }> {
    try {
      const rows = await this.showtimeRepository.query(
        `SELECT fn_showtime_revenue($1::uuid, $2::boolean) AS revenue`,
        [id, includePending],
      );
      return { showtime_id: id, revenue: Number(rows[0]?.revenue ?? 0) };
    } catch (error) {
      this.fail('fn_showtime_revenue', error);
    }
  }

  async freeSlotViaFunction(q: FreeSlotQueryDto): Promise<{ room_id: string; date: string; free_slot: string | null }> {
    try {
      const rows = await this.showtimeRepository.query(
        `SELECT fn_find_next_free_slot($1::uuid, $2::date, $3::int) AS free_slot`,
        [q.room_id, q.date, q.duration_minutes ?? 120],
      );
      return { room_id: q.room_id, date: q.date, free_slot: rows[0]?.free_slot ?? null };
    } catch (error) {
      this.fail('fn_find_next_free_slot', error);
    }
  }

  // ===========================================================================
  // LUỒNG ĐẶT VÉ: SƠ ĐỒ GHẾ THEO SUẤT CHIẾU (ghế đã bán / đang giữ chỗ)
  // Cùng điều kiện với trigger chống trùng ghế: đơn confirmed, hoặc pending còn hạn.
  // ===========================================================================

  async listSeatsForShowtime(id: string) {
    try {
      const [showtime] = await this.showtimeRepository.manager.query(
        `SELECT st.id AS showtime_id, st.room_id, st.base_price, st.start_time, st.end_time,
                st.status::TEXT AS status, st.language, st.subtitle_type::TEXT AS subtitle_type,
                m.id AS movie_id, m.title AS movie_title, m.age_rating, m.poster_url,
                m.duration_minutes, r.name AS room_name, r.room_type::TEXT AS room_type,
                st.format_id, f.format_name,
                c.id AS cinema_id, c.name AS cinema_name
         FROM public.showtime st
         JOIN public.movie m ON m.id = st.movie_id
         JOIN public.room r ON r.id = st.room_id
         JOIN public.cinema c ON c.id = r.cinema_id
         LEFT JOIN public.format f ON f.id = st.format_id
         WHERE st.id = $1::uuid AND st.deleted_at IS NULL`,
        [id],
      );
      if (!showtime) {
        throw new NotFoundException(`Suất chiếu "${id}" không tồn tại hoặc đã bị xóa.`);
      }

      const seats = await this.showtimeRepository.manager.query(
        `SELECT
           s.id,
           s."row",
           s.col,
           s."row" || s.col                      AS seat_label,
           s.seat_type_id,
           sty.code::TEXT                        AS seat_type_code,
           sty.name                              AS seat_type_name,
           sty.surcharge,
           sty.color,
           ($2::numeric + sty.surcharge)         AS price,
           EXISTS (
             SELECT 1
             FROM public.booking_detail bd
             JOIN public.booking b ON b.id = bd.booking_id
             WHERE b.showtime_id = $1::uuid
               AND bd.seat_id = s.id
               AND bd.status <> 'cancelled'
               AND bd.deleted_at IS NULL
               AND b.deleted_at IS NULL
               AND (
                 b.status = 'confirmed'
                 OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
               )
           )                                     AS is_booked
         FROM public.seat s
         JOIN public.seat_type sty ON sty.id = s.seat_type_id
         WHERE s.room_id = $3::uuid
           AND s.deleted_at IS NULL
         ORDER BY s."row" ASC, s.col::int ASC`,
        [id, showtime.base_price, showtime.room_id],
      );

      return {
        showtime,
        total_seats: seats.length,
        booked_seats: seats.filter((seat: { is_booked: boolean }) => seat.is_booked).length,
        seats,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.fail('listSeatsForShowtime', error);
    }
  }
}
