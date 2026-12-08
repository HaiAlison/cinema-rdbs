import {
  Injectable,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { DataSource } from 'typeorm';

/**
 * Dọn trạng thái phụ thuộc thời gian mà trigger không tự cập nhật được:
 *  - fn_close_finished_showtimes(): suất upcoming/open/full đã qua end_time -> 'ended'
 *    (nếu không, suất cũ kẹt ở 'open' và chặn xóa phim / ngưng rạp).
 *  - fn_refresh_movie_now_showing(): tính lại movie.is_now_showing khi sang ngày mới.
 * Dùng setInterval giống BookingExpiryService (không phụ thuộc @nestjs/schedule).
 */
@Injectable()
export class ShowtimeMaintenanceService
  implements OnModuleInit, OnModuleDestroy
{
  private static readonly SWEEP_MS = 60_000;
  private readonly logger = new Logger(ShowtimeMaintenanceService.name);
  private running = false;
  private timer?: NodeJS.Timeout;

  constructor(private readonly dataSource: DataSource) {}

  onModuleInit(): void {
    void this.sweep();
    this.timer = setInterval(
      () => void this.sweep(),
      ShowtimeMaintenanceService.SWEEP_MS,
    );
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  async sweep(): Promise<void> {
    if (this.running) return;
    this.running = true;
    try {
      const [{ closed }] = await this.dataSource.query(
        `SELECT public.fn_close_finished_showtimes() AS closed`,
      );
      if (closed > 0)
        this.logger.log(`Đã chuyển ${closed} suất chiếu sang ended`);

      const [{ refreshed }] = await this.dataSource.query(
        `SELECT public.fn_refresh_movie_now_showing() AS refreshed`,
      );
      if (refreshed > 0) {
        this.logger.log(`Đã cập nhật is_now_showing cho ${refreshed} phim`);
      }
    } catch (error) {
      // DB chưa chạy db-init (thiếu hàm) thì chỉ cảnh báo, không làm sập app
      this.logger.warn(
        `Bảo trì suất chiếu thất bại: ${(error as Error).message}`,
      );
    } finally {
      this.running = false;
    }
  }
}
