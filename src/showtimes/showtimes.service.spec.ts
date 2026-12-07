jest.mock('../entities/showtime.entity', () => ({
  ShowtimeEntity: class ShowtimeEntity {},
}));

import { ValidationPipe } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { ShowtimeEntity } from '../entities/showtime.entity';
import { DEFAULT_LIMIT_NUMBER, DEFAULT_PAGE_NUMBER } from '../utils/common/constant';
import { SearchShowtimeDto } from './dto/showtime-procedure.dto';
import { ShowtimesService } from './showtimes.service';

describe('ShowtimesService.searchViaProcedure', () => {
  let service: ShowtimesService;
  const mockQuery = jest.fn();

  beforeEach(async () => {
    mockQuery.mockReset();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ShowtimesService,
        {
          provide: getRepositoryToken(ShowtimeEntity),
          useValue: { query: mockQuery },
        },
      ],
    }).compile();

    service = module.get<ShowtimesService>(ShowtimesService);
  });

  it('trả về PaginationResponse với offset/limit mặc định', async () => {
    const fakeRows = [{ showtime_id: 's1', movie_name: 'Starfall' }];
    mockQuery
      .mockResolvedValueOnce(fakeRows)
      .mockResolvedValueOnce([{ total: 1 }]);

    const res = await service.searchViaProcedure({});

    expect(mockQuery).toHaveBeenCalledTimes(2);
    expect(mockQuery.mock.calls[0][1]).toEqual([
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      null,
      DEFAULT_LIMIT_NUMBER,
      0,
    ]);
    expect(res).toEqual({
      results: fakeRows,
      offset: DEFAULT_PAGE_NUMBER,
      limit: DEFAULT_LIMIT_NUMBER,
      totalItems: 1,
      totalPages: 1,
    });
  });

  it('tính skip và totalPages chính xác theo offset và limit', async () => {
    const fakeRows = [{ showtime_id: 's11' }, { showtime_id: 's12' }];
    mockQuery
      .mockResolvedValueOnce(fakeRows)
      .mockResolvedValueOnce([{ total: 23 }]);

    const res = await service.searchViaProcedure({
      search: 'CGV',
      sort_by: 'base_price',
      sort_dir: 'DESC',
      offset: 2,
      limit: 10,
    });

    expect(mockQuery.mock.calls[0][0]).toContain('ORDER BY base_price DESC');
    expect(mockQuery.mock.calls[0][0]).toContain('LIMIT $8 OFFSET $9');
    expect(mockQuery.mock.calls[0][1]).toEqual([
      'CGV',
      undefined,
      undefined,
      undefined,
      undefined,
      undefined,
      null,
      10,
      10,
    ]);
    expect(res).toEqual({
      results: fakeRows,
      offset: 2,
      limit: 10,
      totalItems: 23,
      totalPages: 3,
    });
  });

  it('trả về totalItems = 0 và totalPages = 0 khi không có kết quả', async () => {
    mockQuery.mockResolvedValueOnce([]).mockResolvedValueOnce([{ total: 0 }]);

    const res = await service.searchViaProcedure({ offset: 1, limit: 10 });

    expect(res).toEqual({
      results: [],
      offset: 1,
      limit: 10,
      totalItems: 0,
      totalPages: 0,
    });
  });

  it('chuyển đổi query string offset/limit qua ValidationPipe', async () => {
    const pipe = new ValidationPipe({ transform: true });
    const dto = await pipe.transform(
      { offset: '3', limit: '15', search: '' },
      { type: 'query', metatype: SearchShowtimeDto },
    );
    expect(dto.offset).toBe(3);
    expect(dto.limit).toBe(15);
    expect(dto.search).toBeUndefined();
  });
});
