import {
  Injectable,
  InternalServerErrorException,
  Logger,
} from '@nestjs/common';
import { DataSource } from 'typeorm';
import {
  OccupancyReportQueryDto,
  ReportFilterDto,
  ReportGroupBy,
  RevenueReportQueryDto,
  SummaryReportQueryDto,
} from './reports.dto';

/**
 * Reports written as plain SQL (no stored procedures). Revenue only counts confirmed
 * bookings; a ticket is sold while its booking_detail is active or used.
 *
 * Every query takes the shared filters at fixed positions: $1 date_from, $2 date_to,
 * $3 cinema_id (each NULL when not given), so the WHERE clause stays one static string.
 */

/** A timestamptz as a calendar day in Vietnam time. */
const localDay = (column: string) =>
  `(${column} AT TIME ZONE 'Asia/Ho_Chi_Minh')::date`;

/** WHERE conditions for $1..$3, applied to the given timestamp column. */
const sharedFilters = (dateColumn: string) => `
  AND ($1::date IS NULL OR ${localDay(dateColumn)} >= $1::date)
  AND ($2::date IS NULL OR ${localDay(dateColumn)} <= $2::date)
  AND ($3::uuid IS NULL OR c.id = $3::uuid)`;

/** Sold tickets per booking. */
const TICKET_COUNTS_CTE = `
  ticket_counts AS (
    SELECT bd.booking_id, COUNT(*)::int AS tickets
    FROM public.booking_detail bd
    WHERE bd.deleted_at IS NULL AND bd.status IN ('active', 'used')
    GROUP BY bd.booking_id
  )`;

/** Confirmed bookings joined to their showtime, movie, room and cinema. */
const CONFIRMED_BOOKINGS = `
  FROM public.booking b
  JOIN public.showtime st ON st.id = b.showtime_id
  JOIN public.movie m     ON m.id = st.movie_id
  JOIN public.room r      ON r.id = st.room_id
  JOIN public.cinema c    ON c.id = r.cinema_id
  LEFT JOIN ticket_counts t ON t.booking_id = b.id
  WHERE b.deleted_at IS NULL
    AND b.status = 'confirmed'`;

/** Money and volume measures over CONFIRMED_BOOKINGS. */
const REVENUE_MEASURES = `
  COUNT(b.id)::int                  AS bookings,
  COALESCE(SUM(t.tickets), 0)::int  AS tickets_sold,
  SUM(b.ticket_total)               AS ticket_revenue,
  SUM(b.combo_total)                AS combo_revenue,
  SUM(b.discount_amount)            AS discount_amount,
  SUM(b.final_amount)               AS net_revenue`;

/** Key and label of each grouping; the DTO only lets these names through. */
const GROUPINGS: Record<ReportGroupBy, { key: string; label: string }> = {
  cinema: { key: 'c.id::text', label: 'c.name' },
  movie: { key: 'm.id::text', label: 'm.title' },
  room: { key: 'r.id::text', label: "c.name || ' · ' || r.name" },
  month: {
    key: `to_char(b.booking_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM')`,
    label: `to_char(b.booking_time AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM')`,
  },
};

@Injectable()
export class ReportsService {
  private readonly logger = new Logger(ReportsService.name);

  constructor(private readonly dataSource: DataSource) {}

  /** Revenue per cinema and movie, by booking date (WHERE filters + HAVING on net revenue). */
  revenue(query: RevenueReportQueryDto) {
    return this.run(
      'revenue',
      `
      WITH ${TICKET_COUNTS_CTE}
      SELECT
        c.id    AS cinema_id,
        c.name  AS cinema_name,
        m.id    AS movie_id,
        m.title AS movie_title,
        COUNT(DISTINCT st.id)::int AS showtimes,
        ${REVENUE_MEASURES}
      ${CONFIRMED_BOOKINGS}
      ${sharedFilters('b.booking_time')}
      GROUP BY c.id, c.name, m.id, m.title
      HAVING ($4::numeric IS NULL OR SUM(b.final_amount) >= $4::numeric)
      ORDER BY net_revenue DESC, cinema_name, movie_title
      `,
      [...this.filterParams(query), query.min_revenue ?? null],
    );
  }

  /** Revenue grouped by cinema, movie, room or month (GROUP BY + HAVING on net revenue). */
  summary(query: SummaryReportQueryDto) {
    const group = GROUPINGS[query.group_by ?? 'cinema'];
    return this.run(
      'summary',
      `
      WITH ${TICKET_COUNTS_CTE}
      SELECT
        ${group.key}   AS group_key,
        ${group.label} AS group_label,
        ${REVENUE_MEASURES},
        ROUND(AVG(b.final_amount), 2) AS avg_booking_value
      ${CONFIRMED_BOOKINGS}
      ${sharedFilters('b.booking_time')}
      GROUP BY ${group.key}, ${group.label}
      HAVING ($4::numeric IS NULL OR SUM(b.final_amount) >= $4::numeric)
      ORDER BY net_revenue DESC, group_label
      `,
      [...this.filterParams(query), query.min_revenue ?? null],
    );
  }

  /** Seats sold against room capacity per showtime, by showtime date. */
  occupancy(query: OccupancyReportQueryDto) {
    return this.run(
      'occupancy',
      `
      WITH ${TICKET_COUNTS_CTE},
      sold AS (
        SELECT
          b.showtime_id,
          COALESCE(SUM(t.tickets), 0)::int AS seats_sold,
          SUM(b.final_amount)              AS net_revenue
        FROM public.booking b
        LEFT JOIN ticket_counts t ON t.booking_id = b.id
        WHERE b.deleted_at IS NULL AND b.status = 'confirmed'
        GROUP BY b.showtime_id
      ),
      rows AS (
        SELECT
          st.id               AS showtime_id,
          st.start_time,
          st.status::text     AS status,
          c.name              AS cinema_name,
          r.name              AS room_name,
          m.title             AS movie_title,
          r.total_seats,
          COALESCE(s.seats_sold, 0)  AS seats_sold,
          ROUND(100.0 * COALESCE(s.seats_sold, 0) / NULLIF(r.total_seats, 0), 1) AS occupancy_pct,
          COALESCE(s.net_revenue, 0.00) AS net_revenue
        FROM public.showtime st
        JOIN public.movie m  ON m.id = st.movie_id
        JOIN public.room r   ON r.id = st.room_id
        JOIN public.cinema c ON c.id = r.cinema_id
        LEFT JOIN sold s     ON s.showtime_id = st.id
        WHERE st.deleted_at IS NULL
        ${sharedFilters('st.start_time')}
      )
      SELECT * FROM rows
      WHERE ($4::numeric IS NULL OR COALESCE(occupancy_pct, 0) <= $4::numeric)
      ORDER BY start_time DESC
      LIMIT $5
      `,
      [
        ...this.filterParams(query),
        query.max_occupancy ?? null,
        query.limit ?? 100,
      ],
    );
  }

  /**
   * Overview cards: all-time confirmed revenue and bookings, this month against last month
   * (Vietnam time; the change is null when last month had nothing), movies now showing and
   * customer accounts.
   */
  async overview() {
    const [row] = await this.run(
      'overview',
      `
      WITH confirmed AS (
        SELECT
          b.final_amount,
          date_trunc('month', b.booking_time AT TIME ZONE 'Asia/Ho_Chi_Minh') AS month
        FROM public.booking b
        WHERE b.deleted_at IS NULL AND b.status = 'confirmed'
      ),
      months AS (
        SELECT date_trunc('month', now() AT TIME ZONE 'Asia/Ho_Chi_Minh') AS this_month
      ),
      totals AS (
        SELECT
          COALESCE(SUM(c.final_amount), 0.00)                                         AS total_revenue,
          COUNT(c.month)::int                                                         AS total_bookings,
          COALESCE(SUM(c.final_amount) FILTER (WHERE c.month = m.this_month), 0.00)  AS revenue_this_month,
          COALESCE(SUM(c.final_amount) FILTER (
            WHERE c.month = m.this_month - interval '1 month'), 0.00)                AS revenue_last_month,
          COUNT(c.month) FILTER (WHERE c.month = m.this_month)::int                  AS bookings_this_month,
          COUNT(c.month) FILTER (
            WHERE c.month = m.this_month - interval '1 month')::int                  AS bookings_last_month
        FROM months m
        LEFT JOIN confirmed c ON true
        GROUP BY m.this_month
      )
      SELECT
        t.*,
        ROUND(100.0 * (t.revenue_this_month - t.revenue_last_month)
          / NULLIF(t.revenue_last_month, 0), 1)                                       AS revenue_change_pct,
        ROUND(100.0 * (t.bookings_this_month - t.bookings_last_month)
          / NULLIF(t.bookings_last_month, 0), 1)                                      AS bookings_change_pct,
        (SELECT COUNT(*)::int FROM public.movie mv
          WHERE mv.deleted_at IS NULL AND mv.status = 'now_showing')                  AS active_movies,
        (SELECT COUNT(*)::int FROM public.users u
          WHERE u.deleted_at IS NULL AND u.role = 'customer')                          AS registered_users
      FROM totals t
      `,
      [],
    );
    return row;
  }

  private filterParams(
    query: ReportFilterDto,
  ): [string | null, string | null, string | null] {
    return [
      query.date_from ?? null,
      query.date_to ?? null,
      query.cinema_id ?? null,
    ];
  }

  private async run(name: string, sql: string, params: unknown[]) {
    try {
      return await this.dataSource.query(sql, params);
    } catch (error) {
      this.logger.error(
        `Lỗi chạy báo cáo ${name}: ${(error as Error)?.message}`,
      );
      throw new InternalServerErrorException(`Không thể chạy báo cáo ${name}.`);
    }
  }
}
