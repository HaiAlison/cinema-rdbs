import { Injectable, InternalServerErrorException, Logger } from '@nestjs/common';
import { DataSource } from 'typeorm';

@Injectable()
export class CombosService {
  private readonly logger = new Logger(CombosService.name);

  constructor(private readonly dataSource: DataSource) {}

  /** Danh sách combo bắp nước đang bán (status = active, chưa xóa mềm). */
  async listActiveCombos() {
    try {
      return await this.dataSource.query(
        `SELECT id, name, description, unit_price, image_url, status::TEXT AS status
         FROM public.combo
         WHERE deleted_at IS NULL AND status = 'active'
         ORDER BY unit_price ASC, name ASC`,
      );
    } catch (error) {
      this.logger.error(`Lỗi lấy danh sách combo: ${(error as Error)?.message}`);
      throw new InternalServerErrorException('Không thể lấy danh sách combo.');
    }
  }
}
