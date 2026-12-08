import {
  Injectable,
  InternalServerErrorException,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { DataSource } from 'typeorm';

/**
 * Khuyến mãi cho luồng đặt vé. Áp mã thật sự vẫn qua sp_update_booking (PATCH /bookings/:id
 * với promotion_id) để DB kiểm tra hiệu lực, lượt dùng, giới hạn mỗi khách, đơn tối thiểu
 * và tính trần giảm giá. Endpoint này chỉ liệt kê mã đang chạy và ước tính trước bằng cùng
 * hàm fn_calc_promotion_max_discount, kèm điều kiện áp dụng (promotion_condition) và lý do nếu
 * đơn chưa đủ điều kiện (fn_promotion_condition_violation). Phương thức thanh toán được kiểm tra
 * lại khi xác nhận thanh toán; ở đây chỉ trả về danh sách payment_methods để giao diện giới hạn lựa chọn.
 */
@Injectable()
export class PromotionsService {
  private readonly logger = new Logger(PromotionsService.name);

  constructor(private readonly dataSource: DataSource) {}

  async listAvailable(bookingId?: string) {
    let booking:
      | {
          id: string;
          user_id: string;
          showtime_id: string;
          booking_time: Date;
          ticket_total: string;
          combo_total: string;
          promotion_id: string | null;
          ticket_count: number;
        }
      | undefined;

    if (bookingId) {
      [booking] = await this.dataSource.query(
        `SELECT b.id, b.user_id, b.showtime_id, b.booking_time, b.ticket_total, b.combo_total,
                b.promotion_id,
                (SELECT COUNT(*)::INT FROM public.booking_detail bd
                 WHERE bd.booking_id = b.id AND bd.deleted_at IS NULL
                   AND bd.status <> 'cancelled') AS ticket_count
         FROM public.booking b WHERE b.id = $1::uuid AND b.deleted_at IS NULL`,
        [bookingId],
      );
      if (!booking) {
        throw new NotFoundException(
          `Không tìm thấy đơn đặt vé "${bookingId}".`,
        );
      }
    }

    try {
      const gross = booking
        ? Number(booking.ticket_total) + Number(booking.combo_total)
        : null;
      const rows = await this.dataSource.query(
        `SELECT p.id, p.code, p.name, p.discount_type::TEXT AS discount_type,
                p.min_order_value, p.start_time, p.end_time,
                p.usage_limit, p.used_count, p.per_user_limit,
                pp.percentage, pp.max_discount, fa.fixed_discount, fc.free_quantity,
                COALESCE((
                  SELECT json_agg(json_build_object('id', c.id, 'name', c.name, 'unit_price', c.unit_price)
                                  ORDER BY c.unit_price DESC)
                  FROM public.promotion_combo pc
                  JOIN public.combo c ON c.id = pc.combo_id
                  WHERE pc.promotion_id = p.id AND c.deleted_at IS NULL AND c.status = 'active'
                ), '[]'::json) AS free_combos,
                (SELECT json_build_object(
                          'min_tier', pc.min_tier,
                          'new_customer_only', pc.new_customer_only,
                          'first_booking_of_day', pc.first_booking_of_day,
                          'min_tickets', pc.min_tickets,
                          'showtime_weekdays', pc.showtime_weekdays,
                          'showtime_from', to_char(pc.showtime_from, 'HH24:MI'),
                          'showtime_to', to_char(pc.showtime_to, 'HH24:MI'),
                          'room_types', pc.room_types,
                          'payment_methods', pc.payment_methods)
                 FROM public.promotion_condition pc WHERE pc.promotion_id = p.id) AS conditions,
                CASE WHEN $1::uuid IS NULL THEN NULL
                     ELSE public.fn_promotion_condition_violation(
                       p.id, $2::uuid, $5::uuid, $6::int, NULL, $1::uuid, $7::timestamptz)
                END AS condition_reason,
                CASE WHEN $1::uuid IS NULL THEN NULL ELSE (
                  SELECT COUNT(*)::INT FROM public.booking b
                  WHERE b.user_id = $2::uuid AND b.promotion_id = p.id
                    AND b.id <> $1::uuid AND b.status IN ('pending', 'confirmed')
                    AND b.deleted_at IS NULL
                ) END AS user_uses,
                CASE WHEN $1::uuid IS NULL THEN NULL
                     ELSE public.fn_calc_promotion_max_discount(p.id, $3::numeric, $4::numeric)
                END AS estimated_discount
         FROM public.promotion p
         LEFT JOIN public.percentage_promo pp ON pp.promotion_id = p.id
         LEFT JOIN public.fixed_amount_promo fa ON fa.promotion_id = p.id
         LEFT JOIN public.free_combo_promo fc ON fc.promotion_id = p.id
         WHERE p.deleted_at IS NULL
           AND p.status = 'active'
           AND now() BETWEEN p.start_time AND p.end_time
         ORDER BY p.min_order_value ASC, p.name ASC`,
        [
          booking?.id ?? null,
          booking?.user_id ?? null,
          gross ?? 0,
          booking ? Number(booking.combo_total) : 0,
          booking?.showtime_id ?? null,
          booking?.ticket_count ?? null,
          booking?.booking_time ?? null,
        ],
      );

      return rows.map((row: Record<string, any>) => {
        const applied = booking?.promotion_id === row.id;
        let reason: string | null = null;
        if (!applied) {
          if (row.usage_limit !== null && row.used_count >= row.usage_limit) {
            reason = 'Chương trình đã hết lượt sử dụng.';
          } else if (
            row.per_user_limit !== null &&
            row.user_uses !== null &&
            row.user_uses >= row.per_user_limit
          ) {
            reason = `Khách đã dùng mã này ${row.user_uses}/${row.per_user_limit} lần.`;
          } else if (row.condition_reason) {
            reason = row.condition_reason;
          } else if (
            gross !== null &&
            gross < Number(row.min_order_value ?? 0)
          ) {
            reason = `Đơn tối thiểu ${Number(
              row.min_order_value,
            ).toLocaleString('vi-VN')} ₫.`;
          } else if (
            row.discount_type === 'free_combo' &&
            booking &&
            Number(row.estimated_discount) <= 0
          ) {
            reason = 'Cần thêm combo bắp nước vào đơn để nhận quà tặng.';
          }
        }
        return {
          ...row,
          is_applied: applied,
          eligible: booking ? applied || reason === null : null,
          ineligible_reason: reason,
        };
      });
    } catch (error) {
      this.logger.error(`listAvailable: ${(error as Error).message}`);
      throw new InternalServerErrorException(
        'Không thể lấy danh sách khuyến mãi.',
      );
    }
  }
}
