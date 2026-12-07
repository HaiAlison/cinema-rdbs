import {
  ConflictException,
  InternalServerErrorException,
} from '@nestjs/common';
import { DataSource } from 'typeorm';
import { DbInitService } from './db-init.service';

describe('DbInitService', () => {
  const createMockDataSource = (queryImpl?: jest.Mock) => {
    const queryMock = queryImpl ?? jest.fn().mockResolvedValue([]);
    const queryRunner = {
      connect: jest.fn().mockResolvedValue(undefined),
      startTransaction: jest.fn().mockResolvedValue(undefined),
      commitTransaction: jest.fn().mockResolvedValue(undefined),
      rollbackTransaction: jest.fn().mockResolvedValue(undefined),
      isTransactionActive: true,
      query: queryMock,
      release: jest.fn().mockResolvedValue(undefined),
    };
    const dataSource = {
      createQueryRunner: jest.fn().mockReturnValue(queryRunner),
      query: queryMock,
    } as unknown as DataSource;

    return { dataSource, queryRunner, queryMock };
  };

  it('executes schemas in strict FK dependency order inside a single transaction and commits', async () => {
    const { dataSource, queryMock, queryRunner } = createMockDataSource();
    const service = new DbInitService(dataSource);

    const res = await service.initDatabase({
      modules: ['booking', 'showtime', 'movie', 'cinema_room_seat', 'user'],
    });

    expect(res.success).toBe(true);
    expect(res.transactional).toBe(true);
    expect(res.summary.totalFiles).toBe(20);
    expect(res.summary.succeeded).toBe(20);
    expect(res.summary.failed).toBe(0);
    expect(queryRunner.startTransaction).toHaveBeenCalledTimes(1);
    expect(queryRunner.commitTransaction).toHaveBeenCalledTimes(1);
    expect(queryRunner.rollbackTransaction).not.toHaveBeenCalled();
    expect(queryMock).toHaveBeenCalledTimes(20);
    expect(queryRunner.release).toHaveBeenCalledTimes(1);

    const executedFiles = res.steps.map((s) => s.file);
    expect(executedFiles.slice(0, 5)).toEqual([
      'user/01_user_module_schema.sql',
      'cinema_room_seat/01_cinema_room_seat_schema.sql',
      'movie/01_movie_module_schema.sql',
      'showtime/01_showtime_module_schema.sql',
      'booking/01_booking_module_schema.sql',
    ]);
    expect(executedFiles.slice(5, 10)).toEqual([
      'user/03_user_module_procedures.sql',
      'cinema_room_seat/03_cinema_room_seat_procedures.sql',
      'movie/03_movie_module_procedures.sql',
      'showtime/03_showtime_module_procedures.sql',
      'booking/03_booking_module_procedures.sql',
    ]);
  });

  it('rolls back the entire transaction on first error when continueOnError is false', async () => {
    const queryMock = jest
      .fn()
      .mockResolvedValueOnce([])
      .mockRejectedValueOnce(new Error('syntax error in cinema schema'));
    const { dataSource, queryRunner } = createMockDataSource(queryMock);
    const service = new DbInitService(dataSource);

    await expect(
      service.initDatabase({
        includeProcedures: false,
        includeTriggers: false,
        includeFunctions: false,
        continueOnError: false,
      }),
    ).rejects.toThrow(InternalServerErrorException);

    expect(queryMock).toHaveBeenCalledTimes(2);
    expect(queryRunner.startTransaction).toHaveBeenCalledTimes(1);
    expect(queryRunner.rollbackTransaction).toHaveBeenCalledTimes(1);
    expect(queryRunner.commitTransaction).not.toHaveBeenCalled();
    expect(queryRunner.release).toHaveBeenCalledTimes(1);
  });

  it('uses savepoints and commits successful steps when continueOnError is true', async () => {
    const queryMock = jest.fn((sql: string) => {
      if (sql.includes('CREATE TABLE IF NOT EXISTS public.cinema')) {
        return Promise.reject(new Error('column missing'));
      }
      return Promise.resolve([]);
    });
    const { dataSource, queryRunner } = createMockDataSource(queryMock);
    const service = new DbInitService(dataSource);

    const res = await service.initDatabase({
      includeProcedures: false,
      includeTriggers: false,
      includeFunctions: false,
      continueOnError: true,
    });

    expect(res.success).toBe(false);
    expect(res.summary).toEqual({
      totalFiles: 5,
      succeeded: 4,
      failed: 1,
    });
    expect(res.steps[1].status).toBe('failed');
    expect(res.steps[1].error).toContain('column missing');
    expect(queryMock).toHaveBeenCalledWith('SAVEPOINT sp_db_init_2');
    expect(queryMock).toHaveBeenCalledWith(
      'ROLLBACK TO SAVEPOINT sp_db_init_2',
    );
    expect(queryRunner.commitTransaction).toHaveBeenCalledTimes(1);
  });

  it('strips top-level BEGIN; and COMMIT; from sample data files while keeping PL/pgSQL BEGIN blocks', async () => {
    const { dataSource, queryMock } = createMockDataSource();
    const service = new DbInitService(dataSource);

    await service.initDatabase({
      modules: ['cinema_room_seat'],
      includeSchema: false,
      includeProcedures: false,
      includeTriggers: false,
      includeFunctions: false,
      includeSampleData: true,
    });

    const executedSql = queryMock.mock.calls[0][0] as string;
    expect(executedSql).not.toMatch(/^\s*BEGIN\s*;\s*$/im);
    expect(executedSql).not.toMatch(/^\s*COMMIT\s*;\s*$/im);
  });

  it('rejects concurrent initDatabase calls with ConflictException', async () => {
    let resolveFirst!: () => void;
    const firstQueryPromise = new Promise<void>((resolve) => {
      resolveFirst = resolve;
    });
    const queryMock = jest.fn().mockReturnValue(firstQueryPromise);
    const { dataSource } = createMockDataSource(queryMock);
    const service = new DbInitService(dataSource);

    const firstCall = service.initDatabase({
      modules: ['user'],
      includeProcedures: false,
      includeTriggers: false,
      includeFunctions: false,
    });

    await expect(service.initDatabase({ modules: ['user'] })).rejects.toThrow(
      ConflictException,
    );

    resolveFirst();
    await firstCall;
  });
});
