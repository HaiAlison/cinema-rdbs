import {
  ConflictException,
  Injectable,
  InternalServerErrorException,
  Logger,
} from '@nestjs/common';
import { existsSync } from 'fs';
import { readFile } from 'fs/promises';
import * as path from 'path';
import { DataSource } from 'typeorm';
import { DbInitDto, SQL_MODULE_NAMES, SqlModuleName } from './dto/db-init.dto';

export type SqlPhase =
  | 'schema'
  | 'procedures'
  | 'triggers'
  | 'functions'
  | 'sample_data';

interface SqlModuleFiles {
  schema: string;
  sample_data: string;
  procedures: string;
  triggers: string;
  functions: string;
}

export interface SqlExecutionStepResult {
  order: number;
  phase: SqlPhase;
  module: SqlModuleName;
  file: string;
  status: 'success' | 'failed';
  durationMs: number;
  error?: string;
}

/**
 * Thứ tự phụ thuộc khóa ngoại giữa 5 module:
 * 1. user             -> độc lập (users, membership, point_transaction)
 * 2. cinema_room_seat -> độc lập (cinema, seat_type, room, seat)
 * 3. movie            -> độc lập (format, movie, movie_format)
 * 4. showtime         -> FK tới movie và room
 * 5. booking          -> FK tới users, showtime (và seat nếu đồng bộ EERD)
 *
 * Lưu ý: Toàn bộ 01_schema của 5 module chạy trước 03_procedures -> 04_triggers -> 05_functions
 * để các hàm LANGUAGE sql (kiểm tra bảng ngay lúc CREATE FUNCTION) và trigger liên bảng không bị thiếu bảng.
 */
const MODULE_EXECUTION_ORDER: readonly SqlModuleName[] = SQL_MODULE_NAMES;

const MODULE_SQL_FILES: Record<SqlModuleName, SqlModuleFiles> = {
  user: {
    schema: 'user/01_user_module_schema.sql',
    sample_data: 'user/02_user_module_sample_data.sql',
    procedures: 'user/03_user_module_procedures.sql',
    triggers: 'user/04_user_module_triggers.sql',
    functions: 'user/05_user_module_functions.sql',
  },
  cinema_room_seat: {
    schema: 'cinema_room_seat/01_cinema_room_seat_schema.sql',
    sample_data: 'cinema_room_seat/02_cinema_room_seat_sample_data.sql',
    procedures: 'cinema_room_seat/03_cinema_room_seat_procedures.sql',
    triggers: 'cinema_room_seat/04_cinema_room_seat_triggers.sql',
    functions: 'cinema_room_seat/05_cinema_room_seat_functions.sql',
  },
  movie: {
    schema: 'movie/01_movie_module_schema.sql',
    sample_data: 'movie/02_movie_module_sample_data.sql',
    procedures: 'movie/03_movie_module_procedures.sql',
    triggers: 'movie/04_movie_module_triggers.sql',
    functions: 'movie/05_movie_module_functions.sql',
  },
  showtime: {
    schema: 'showtime/01_showtime_module_schema.sql',
    sample_data: 'showtime/02_showtime_module_sample_data.sql',
    procedures: 'showtime/03_showtime_module_procedures.sql',
    triggers: 'showtime/04_showtime_module_triggers.sql',
    functions: 'showtime/05_showtime_module_functions.sql',
  },
  booking: {
    schema: 'booking/01_booking_module_schema.sql',
    sample_data: 'booking/02_booking_module_sample_data.sql',
    procedures: 'booking/03_booking_module_procedures.sql',
    triggers: 'booking/04_booking_module_triggers.sql',
    functions: 'booking/05_booking_module_functions.sql',
  },
};

@Injectable()
export class DbInitService {
  private readonly logger = new Logger(DbInitService.name);
  private isInitializing = false;

  constructor(private readonly dataSource: DataSource) {}

  private resolveSqlRootDir(): string {
    const candidates = [
      path.resolve(process.cwd(), 'sql'),
      path.resolve(__dirname, '../../sql'),
      path.resolve(__dirname, '../../../sql'),
    ];

    for (const candidate of candidates) {
      if (existsSync(candidate)) {
        return candidate;
      }
    }

    throw new InternalServerErrorException(
      `Không tìm thấy thư mục sql/. Đã kiểm tra: ${candidates.join(', ')}`,
    );
  }

  private buildExecutionPlan(
    dto: DbInitDto,
  ): Array<{ phase: SqlPhase; module: SqlModuleName; file: string }> {
    const selectedSet = new Set<SqlModuleName>(
      dto.modules?.length ? dto.modules : MODULE_EXECUTION_ORDER,
    );
    // Luôn giữ thứ tự phụ thuộc chuẩn bất kể thứ tự truyền vào trong DTO
    const orderedModules = MODULE_EXECUTION_ORDER.filter((m) =>
      selectedSet.has(m),
    );

    const phases: Array<{ phase: SqlPhase; enabled: boolean }> = [
      { phase: 'schema', enabled: dto.includeSchema ?? true },
      { phase: 'procedures', enabled: dto.includeProcedures ?? true },
      { phase: 'triggers', enabled: dto.includeTriggers ?? true },
      { phase: 'functions', enabled: dto.includeFunctions ?? true },
      { phase: 'sample_data', enabled: dto.includeSampleData ?? false },
    ];

    const plan: Array<{
      phase: SqlPhase;
      module: SqlModuleName;
      file: string;
    }> = [];

    for (const { phase, enabled } of phases) {
      if (!enabled) continue;
      for (const mod of orderedModules) {
        plan.push({
          phase,
          module: mod,
          file: MODULE_SQL_FILES[mod][phase],
        });
      }
    }

    return plan;
  }

  /**
   * Loại bỏ các lệnh BEGIN; / COMMIT; ở cấp file (ngoài khối $$...$$)
   * để không làm commit sớm transaction bao ngoài của API init.
   */
  private stripOuterTransactionControl(sql: string): string {
    const lines = sql.split(/\r?\n/);
    let inDollarQuote = false;

    return lines
      .filter((line) => {
        const dollarMatches = line.match(/\$\$/g);
        if (dollarMatches && dollarMatches.length % 2 === 1) {
          inDollarQuote = !inDollarQuote;
        }
        if (!inDollarQuote && /^\s*(BEGIN|COMMIT)\s*;\s*$/i.test(line)) {
          return false;
        }
        return true;
      })
      .join('\n');
  }

  async initDatabase(dto: DbInitDto = {}) {
    if (this.isInitializing) {
      throw new ConflictException(
        'Quá trình khởi tạo database đang chạy, vui lòng đợi hoàn tất.',
      );
    }

    this.isInitializing = true;
    const startedAt = Date.now();
    const sqlRootDir = this.resolveSqlRootDir();
    const plan = this.buildExecutionPlan(dto);
    const continueOnError = dto.continueOnError ?? false;

    const results: SqlExecutionStepResult[] = [];
    const queryRunner = this.dataSource.createQueryRunner();

    await queryRunner.connect();
    await queryRunner.startTransaction();
    let transactionFinished = false;

    try {
      for (let i = 0; i < plan.length; i++) {
        const step = plan[i];
        const fullPath = path.join(sqlRootDir, step.file);
        const stepStartedAt = Date.now();
        const savepointName = `sp_db_init_${i + 1}`;

        if (!existsSync(fullPath)) {
          const message = `Không tìm thấy file SQL: ${step.file}`;
          results.push({
            order: i + 1,
            phase: step.phase,
            module: step.module,
            file: step.file,
            status: 'failed',
            durationMs: Date.now() - stepStartedAt,
            error: message,
          });
          if (!continueOnError) {
            await queryRunner.rollbackTransaction();
            transactionFinished = true;
            throw new InternalServerErrorException({
              message,
              rolledBack: true,
              failedStep: results[results.length - 1],
              executedSteps: results,
            });
          }
          continue;
        }

        try {
          const rawSql = await readFile(fullPath, 'utf8');
          const cleanSql = this.stripOuterTransactionControl(
            rawSql.replace(/^\uFEFF/, ''),
          );
          this.logger.log(
            `[${i + 1}/${plan.length}] Executing ${step.file} (${step.phase})`,
          );

          if (continueOnError) {
            await queryRunner.query(`SAVEPOINT ${savepointName}`);
          }
          await queryRunner.query(cleanSql);
          if (continueOnError) {
            await queryRunner.query(`RELEASE SAVEPOINT ${savepointName}`);
          }

          results.push({
            order: i + 1,
            phase: step.phase,
            module: step.module,
            file: step.file,
            status: 'success',
            durationMs: Date.now() - stepStartedAt,
          });
        } catch (err: any) {
          if (continueOnError) {
            await queryRunner
              .query(`ROLLBACK TO SAVEPOINT ${savepointName}`)
              .catch(() => undefined);
          }

          const pgMessage =
            err?.driverError?.message || err?.message || 'Unknown SQL error';
          const pgDetail = err?.driverError?.detail;
          const fullMessage = pgDetail
            ? `${pgMessage} (${pgDetail})`
            : pgMessage;

          this.logger.error(
            `[${i + 1}/${plan.length}] Failed ${step.file}: ${fullMessage}`,
          );

          results.push({
            order: i + 1,
            phase: step.phase,
            module: step.module,
            file: step.file,
            status: 'failed',
            durationMs: Date.now() - stepStartedAt,
            error: fullMessage,
          });

          if (!continueOnError) {
            await queryRunner.rollbackTransaction();
            transactionFinished = true;
            throw new InternalServerErrorException({
              message: `Lỗi khi chạy ${step.file}: ${fullMessage} (đã rollback toàn bộ transaction)`,
              rolledBack: true,
              failedStep: results[results.length - 1],
              executedSteps: results,
            });
          }
        }
      }

      await queryRunner.commitTransaction();
      transactionFinished = true;

      const succeeded = results.filter((r) => r.status === 'success').length;
      const failed = results.filter((r) => r.status === 'failed').length;

      return {
        success: failed === 0,
        transactional: true,
        totalDurationMs: Date.now() - startedAt,
        summary: {
          totalFiles: results.length,
          succeeded,
          failed,
        },
        steps: results,
      };
    } catch (err) {
      if (!transactionFinished && queryRunner.isTransactionActive) {
        await queryRunner.rollbackTransaction().catch(() => undefined);
      }
      throw err;
    } finally {
      await queryRunner.release();
      this.isInitializing = false;
    }
  }

  async getDatabaseStatus() {
    const tables = await this.dataSource.query(`
      SELECT tablename
      FROM pg_tables
      WHERE schemaname = 'public'
      ORDER BY tablename;
    `);

    const routines = await this.dataSource.query(`
      SELECT
        p.proname AS name,
        CASE p.prokind
          WHEN 'p' THEN 'procedure'
          WHEN 'f' THEN 'function'
          ELSE p.prokind::text
        END AS kind
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND (p.proname LIKE 'sp\\_%' ESCAPE '\\' OR p.proname LIKE 'fn\\_%' ESCAPE '\\')
      ORDER BY kind, p.proname;
    `);

    const triggers = await this.dataSource.query(`
      SELECT
        t.tgname AS trigger_name,
        c.relname AS table_name
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND NOT t.tgisinternal
      ORDER BY c.relname, t.tgname;
    `);

    const plan = this.buildExecutionPlan({
      includeSchema: true,
      includeProcedures: true,
      includeTriggers: true,
      includeFunctions: true,
      includeSampleData: false,
    });

    return {
      isInitializing: this.isInitializing,
      counts: {
        tables: tables.length,
        procedures: routines.filter((r: any) => r.kind === 'procedure').length,
        functions: routines.filter((r: any) => r.kind === 'function').length,
        triggers: triggers.length,
      },
      tables: tables.map((t: any) => t.tablename),
      routines,
      triggers,
      executionOrder: plan,
    };
  }
}
