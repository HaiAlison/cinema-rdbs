jest.mock('../entities/booking.entity', () => ({
  BookingEntity: class BookingEntity {},
}));

import { ValidationPipe } from '@nestjs/common';
import { Test, TestingModule } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { BookingEntity } from '../entities/booking.entity';
import {
  DEFAULT_LIMIT_NUMBER,
  DEFAULT_PAGE_NUMBER,
} from '../utils/common/constant';
import { BookingsService } from './bookings.service';
import {
  CreateBookingProcedureDto,
  QueryBookingListProcedureDto,
  QueryShowtimeRevenueDto,
} from './dto/booking-procedure.dto';

describe('BookingsService pagination', () => {
  let service: BookingsService;
  const mockManagerQuery = jest.fn();
  const mockRepoQuery = jest.fn();

  beforeEach(async () => {
    mockManagerQuery.mockReset();
    mockRepoQuery.mockReset();

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        BookingsService,
        {
          provide: getRepositoryToken(BookingEntity),
          useValue: {
            query: mockRepoQuery,
            manager: {
              transaction: async (cb: (manager: any) => Promise<any>) =>
                cb({ query: mockManagerQuery }),
            },
          },
        },
      ],
    }).compile();

    service = module.get<BookingsService>(BookingsService);
  });

  it('getBookingListViaProcedure trả về PaginationResponse với mặc định', async () => {
    const fakeRows = [{ id: 'b1' }, { id: 'b2' }];
    mockManagerQuery
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce(fakeRows);

    const res = await service.getBookingListViaProcedure({});

    expect(mockManagerQuery).toHaveBeenCalledTimes(2);
    expect(res).toEqual({
      results: fakeRows,
      offset: DEFAULT_PAGE_NUMBER,
      limit: DEFAULT_LIMIT_NUMBER,
      totalItems: 2,
      totalPages: 1,
    });
  });

  it('getBookingListViaProcedure cắt trang theo offset và limit', async () => {
    const fakeRows = Array.from({ length: 12 }, (_, i) => ({
      id: `b${i + 1}`,
    }));
    mockManagerQuery
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce(fakeRows);

    const res = await service.getBookingListViaProcedure({
      offset: 2,
      limit: 5,
    });

    expect(res).toEqual({
      results: fakeRows.slice(5, 10),
      offset: 2,
      limit: 5,
      totalItems: 12,
      totalPages: 3,
    });
  });

  it('getShowtimeRevenueReportViaProcedure trả về PaginationResponse và xử lý rỗng', async () => {
    mockManagerQuery
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce([]);

    const res = await service.getShowtimeRevenueReportViaProcedure({
      offset: 1,
      limit: 10,
    });

    expect(res).toEqual({
      results: [],
      offset: 1,
      limit: 10,
      totalItems: 0,
      totalPages: 0,
    });
  });

  it('getShowtimeRevenueReportViaProcedure cắt trang đúng với offset/limit', async () => {
    const fakeRows = Array.from({ length: 7 }, (_, i) => ({
      showtime_id: `s${i + 1}`,
    }));
    mockManagerQuery
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce(fakeRows);

    const res = await service.getShowtimeRevenueReportViaProcedure({
      offset: 2,
      limit: 4,
    });

    expect(res).toEqual({
      results: fakeRows.slice(4, 7),
      offset: 2,
      limit: 4,
      totalItems: 7,
      totalPages: 2,
    });
  });

  it('ValidationPipe chuyển đổi offset/limit cho cả 2 DTO', async () => {
    const pipe = new ValidationPipe({ transform: true });
    const listDto = await pipe.transform(
      { offset: '2', limit: '10', status: '' },
      { type: 'query', metatype: QueryBookingListProcedureDto },
    );
    expect(listDto.offset).toBe(2);
    expect(listDto.limit).toBe(10);
    expect(listDto.status).toBeUndefined();

    const revDto = await pipe.transform(
      { offset: '3', limit: '20', movie_name: '' },
      { type: 'query', metatype: QueryShowtimeRevenueDto },
    );
    expect(revDto.offset).toBe(3);
    expect(revDto.limit).toBe(20);
    expect(revDto.movie_name).toBeUndefined();
  });

  it('createBookingViaProcedure truyền seat_ids xuống sp_insert_booking và trả về tổng tiền cùng danh sách vé', async () => {
    const seatIds = [
      '34000001-1111-4111-8111-000000001001',
      '34000001-1111-4111-8111-000000001002',
    ];
    mockRepoQuery
      .mockResolvedValueOnce([{ p_new_booking_id: '55000000-0000-4000-8000-000000000099' }])
      .mockResolvedValueOnce([
        {
          ticket_total: '220000.00',
          combo_total: '0.00',
          discount_amount: '44000.00',
          final_amount: '176000.00',
        },
      ])
      .mockResolvedValueOnce([
        {
          ticket_no: 1,
          seat_id: seatIds[0],
          seat_label: 'J1',
          seat_type: 'vip',
          price: '110000.00',
          qrcode: 'QR-BK2026000099-1',
        },
        {
          ticket_no: 2,
          seat_id: seatIds[1],
          seat_label: 'J2',
          seat_type: 'vip',
          price: '110000.00',
          qrcode: 'QR-BK2026000099-2',
        },
      ]);

    const res = await service.createBookingViaProcedure({
      booking_code: 'BK2026000099',
      user_id: '11111111-1111-1111-1111-111111111101',
      showtime_id: 'a0000000-0000-0000-0000-000000000008',
      seat_ids: seatIds,
    });

    expect(mockRepoQuery).toHaveBeenCalledTimes(3);
    expect(mockRepoQuery.mock.calls[0][1][9]).toEqual(seatIds);
    expect(res).toEqual({
      message: 'Tạo đơn đặt vé "BK2026000099" thành công qua Stored Procedure',
      bookingId: '55000000-0000-4000-8000-000000000099',
      ticketTotal: 220000,
      comboTotal: 0,
      discountAmount: 44000,
      finalAmount: 176000,
      tickets: [
        {
          ticketNo: 1,
          seatId: seatIds[0],
          seatLabel: 'J1',
          seatType: 'vip',
          price: 110000,
          qrcode: 'QR-BK2026000099-1',
        },
        {
          ticketNo: 2,
          seatId: seatIds[1],
          seatLabel: 'J2',
          seatType: 'vip',
          price: 110000,
          qrcode: 'QR-BK2026000099-2',
        },
      ],
    });
  });

  it('createBookingViaProcedure giữ tương thích khi không truyền seat_ids', async () => {
    mockRepoQuery
      .mockResolvedValueOnce([{ p_new_booking_id: '55000000-0000-4000-8000-000000000098' }])
      .mockResolvedValueOnce([
        {
          ticket_total: '180000.00',
          combo_total: '0.00',
          discount_amount: '0.00',
          final_amount: '180000.00',
        },
      ]);

    const res = await service.createBookingViaProcedure({
      booking_code: 'BK2026000098',
      user_id: '11111111-1111-1111-1111-111111111101',
      showtime_id: 'a0000000-0000-0000-0000-000000000008',
      ticket_total: 180000,
    });

    expect(mockRepoQuery).toHaveBeenCalledTimes(2);
    expect(mockRepoQuery.mock.calls[0][1][9]).toBeNull();
    expect(res.tickets).toBeUndefined();
    expect(res.finalAmount).toBe(180000);
  });

  it('ValidationPipe kiểm tra seat_ids hợp lệ, không rỗng và không trùng lặp', async () => {
    const pipe = new ValidationPipe({ transform: true });
    const valid = await pipe.transform(
      {
        booking_code: 'BK2026000100',
        user_id: '11111111-1111-1111-1111-111111111101',
        showtime_id: 'a0000000-0000-0000-0000-000000000008',
        seat_ids: ['34000001-1111-4111-8111-000000001001'],
      },
      { type: 'body', metatype: CreateBookingProcedureDto },
    );
    expect(valid.seat_ids).toEqual(['34000001-1111-4111-8111-000000001001']);

    await expect(
      pipe.transform(
        {
          booking_code: 'BK2026000100',
          user_id: '11111111-1111-1111-1111-111111111101',
          showtime_id: 'a0000000-0000-0000-0000-000000000008',
          seat_ids: [],
        },
        { type: 'body', metatype: CreateBookingProcedureDto },
      ),
    ).rejects.toThrow();

    await expect(
      pipe.transform(
        {
          booking_code: 'BK2026000100',
          user_id: '11111111-1111-1111-1111-111111111101',
          showtime_id: 'a0000000-0000-0000-0000-000000000008',
          seat_ids: [
            '34000001-1111-4111-8111-000000001001',
            '34000001-1111-4111-8111-000000001001',
          ],
        },
        { type: 'body', metatype: CreateBookingProcedureDto },
      ),
    ).rejects.toThrow();
  });
});
