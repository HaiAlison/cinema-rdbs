import {
  Injectable,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BookingEntity } from '../entities/booking.entity';

/**
 * Hết hạn giữ ghế (báo cáo 3.4): đơn `pending` có `expire_at <= now()` được chuyển sang
 * `expired` qua sp_update_booking, để procedure nhả ghế (booking_detail -> cancelled),
 * trả lượt khuyến mãi và hoàn điểm đã dùng. Các truy vấn trùng ghế đã bỏ qua đơn quá hạn,
 * job này chỉ đồng bộ trạng thái lưu trong DB.
 * Dùng setInterval thay cho @nestjs/schedule v3 (gọi util.isString, đã bị gỡ ở Node 24).
 */
@Injectable()
export class BookingExpiryService implements OnModuleInit, OnModuleDestroy {
  private static readonly SWEEP_MS = 30_000;
  private readonly logger = new Logger(BookingExpiryService.name);
  private running = false;
  private timer?: NodeJS.Timeout;

  constructor(
    @InjectRepository(BookingEntity)
    private readonly bookingRepository: Repository<BookingEntity>,
  ) {}

  onModuleInit(): void {
    void this.expireOverdueHolds();
    this.timer = setInterval(
      () => void this.expireOverdueHolds(),
      BookingExpiryService.SWEEP_MS,
    );
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  async expireOverdueHolds(): Promise<void> {
    if (this.running) return;
    this.running = true;
    try {
      const overdue: Array<{ id: string; booking_code: string }> =
        await this.bookingRepository.query(
          `SELECT id, booking_code
             FROM public.booking
            WHERE status = 'pending'
              AND deleted_at IS NULL
              AND expire_at IS NOT NULL
              AND expire_at <= now()
            ORDER BY expire_at
            LIMIT 200`,
        );
      for (const row of overdue) {
        try {
          await this.bookingRepository.query(
            `CALL public.sp_update_booking($1, $2)`,
            [row.id, 'expired'],
          );
          this.logger.log(`Đơn ${row.booking_code} hết hạn giữ ghế -> expired`);
        } catch (error) {
          this.logger.warn(
            `Không chuyển được đơn ${row.booking_code} sang expired: ${(error as Error).message}`,
          );
        }
      }
    } catch (error) {
      this.logger.error(`Quét đơn quá hạn thất bại: ${(error as Error).message}`);
    } finally {
      this.running = false;
    }
  }
}
