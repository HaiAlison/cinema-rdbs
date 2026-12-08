import { Injectable, InternalServerErrorException, Logger } from '@nestjs/common';
import { DataSource } from 'typeorm';

@Injectable()
export class CombosService {
  private readonly logger = new Logger(CombosService.name);

  constructor(private readonly dataSource: DataSource) {}

  /** Danh sách combo bắp nước đang bán (status = active, chưa xóa mềm). */
  async listActiveCombos(search?: string) {
    try {
      return await this.dataSource.query(
        `SELECT id, name, description, unit_price, image_url, status::TEXT AS status
         FROM public.combo
         WHERE deleted_at IS NULL AND status = 'active'
           AND (
             public.fn_search_pattern($1::text) IS NULL
             OR public.fn_search_norm(name) LIKE public.fn_search_pattern($1::text)
             OR public.fn_search_norm(description) LIKE public.fn_search_pattern($1::text)
           )
         ORDER BY unit_price ASC, name ASC`,
        [typeof search === 'string' ? search.trim() || null : null],
      );
    } catch (error) {
      this.logger.error(`Lỗi lấy danh sách combo: ${(error as Error)?.message}`);
      throw new InternalServerErrorException('Không thể lấy danh sách combo.');
    }
  }
}
