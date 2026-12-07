import { ValidationPipe } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { DEFAULT_LIMIT_NUMBER, DEFAULT_PAGE_NUMBER } from '../utils/common/constant';
import { ListRoomsQueryDto } from './rooms.dto';
import { RoomsService } from './rooms.service';

describe('RoomsService.listRooms', () => {
  let service: RoomsService;
  const mockQuery = jest.fn();

  beforeEach(async () => {
    mockQuery.mockReset();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        RoomsService,
        {
          provide: DataSource,
          useValue: { query: mockQuery },
        },
      ],
    }).compile();

    service = module.get<RoomsService>(RoomsService);
  });

  it('trả về PaginationResponse với offset/limit mặc định', async () => {
    const fakeRows = [{ id: 'r1', name: 'Cinema 01', room_type: 'standard' }];
    mockQuery
      .mockResolvedValueOnce(fakeRows)
      .mockResolvedValueOnce([{ total: 1 }]);

    const res = await service.listRooms({});

    expect(mockQuery).toHaveBeenCalledTimes(2);
    expect(mockQuery.mock.calls[0][1]).toEqual([
      null,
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

  it('tính skip và totalPages chính xác theo filter, offset và limit', async () => {
    const fakeRows = [{ id: 'r11', name: 'IMAX 01', room_type: 'imax' }];
    mockQuery
      .mockResolvedValueOnce(fakeRows)
      .mockResolvedValueOnce([{ total: 21 }]);

    const res = await service.listRooms({
      cinema_id: '11111111-1111-1111-1111-111111111111',
      room_type: 'imax',
      offset: 3,
      limit: 10,
    });

    expect(mockQuery.mock.calls[0][0]).toContain('LIMIT $3 OFFSET $4');
    expect(mockQuery.mock.calls[0][1]).toEqual([
      '11111111-1111-1111-1111-111111111111',
      'imax',
      10,
      20,
    ]);
    expect(mockQuery.mock.calls[1][1]).toEqual([
      '11111111-1111-1111-1111-111111111111',
      'imax',
    ]);
    expect(res).toEqual({
      results: fakeRows,
      offset: 3,
      limit: 10,
      totalItems: 21,
      totalPages: 3,
    });
  });

  it('trả về totalItems = 0 và totalPages = 0 khi không có phòng chiếu', async () => {
    mockQuery.mockResolvedValueOnce([]).mockResolvedValueOnce([{ total: 0 }]);

    const res = await service.listRooms({ offset: 1, limit: 10 });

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
      { offset: '2', limit: '15', cinema_id: '', room_type: '' },
      { type: 'query', metatype: ListRoomsQueryDto },
    );
    expect(dto.offset).toBe(2);
    expect(dto.limit).toBe(15);
    expect(dto.cinema_id).toBeUndefined();
    expect(dto.room_type).toBeUndefined();
  });
});
