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
 * hàm fn_calc_promotion_max_discount, kèm lý do nếu đơn chưa đủ điều kiện.
 */
@Injectable()
export class PromotionsService {
  private readonly logger = new Logger(PromotionsService.name);

  constructor(private readonly dataSource: DataSource) {}

  async listAvailable(bookingId?: string) {
    let booking:
      | { id: string; user_id: string; ticket_total: string; combo_total: string; promotion_id: string | null }
      | undefined;

    if (bookingId) {
      [booking] = await this.dataSource.query(
        `SELECT id, user_id, ticket_total, combo_total, promotion_id
         FROM public.booking WHERE id = $1::uuid AND deleted_at IS NULL`,
        [bookingId],
      );
      if (!booking) {
        throw new NotFoundException(`Không tìm thấy đơn đặt vé "${bookingId}".`);
      }
    }

    try {
      const gross = booking ? Number(booking.ticket_total) + Number(booking.combo_total) : null;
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
          } else if (gross !== null && gross < Number(row.min_order_value ?? 0)) {
            reason = `Đơn tối thiểu ${Number(row.min_order_value).toLocaleString('vi-VN')} ₫.`;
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
      throw new InternalServerErrorException('Không thể lấy danh sách khuyến mãi.');
    }
  }
}
