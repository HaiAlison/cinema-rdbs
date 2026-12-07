jest.mock('../entities/booking.entity', () => ({
  BookingEntity: class BookingEntity {},
}));

import { Test, TestingModule } from '@nestjs/testing';
import { BookingsController } from './bookings.controller';
import { BookingsService } from './bookings.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';

describe('BookingsController', () => {
  let controller: BookingsController;
  let service: BookingsService;

  const mockBookingsService = {
    createBookingViaProcedure: jest.fn().mockResolvedValue({
      message: 'Tạo đơn đặt vé thành công',
      bookingId: '55000000-0000-4000-8000-000000000001',
    }),
    updateBookingViaProcedure: jest.fn().mockResolvedValue({
      message: 'Cập nhật đơn đặt vé thành công',
    }),
    deleteBookingViaProcedure: jest.fn().mockResolvedValue({
      message: 'Xóa mềm đơn đặt vé thành công',
    }),
    getBookingListViaProcedure: jest.fn().mockResolvedValue({
      results: [
        {
          id: '55000000-0000-4000-8000-000000000001',
          booking_code: 'BK2026000001',
          status: 'confirmed',
          final_amount: '215200.00',
        },
      ],
      offset: 1,
      limit: 25,
      totalItems: 1,
      totalPages: 1,
    }),
    getShowtimeRevenueReportViaProcedure: jest.fn().mockResolvedValue({
      results: [],
      offset: 1,
      limit: 25,
      totalItems: 0,
      totalPages: 0,
    }),
    addSeatToBooking: jest.fn().mockResolvedValue({
      message: 'Đã thêm ghế C-1',
      ticketNo: 1,
      price: 90000,
    }),
    removeSeatFromBooking: jest.fn().mockResolvedValue({
      message: 'Đã xóa mềm vé #1',
    }),
    addComboToBooking: jest.fn().mockResolvedValue({
      message: 'Đã thêm combo',
    }),
    removeComboFromBooking: jest.fn().mockResolvedValue({
      message: 'Đã xóa mềm combo',
    }),
    createPaymentForBooking: jest.fn().mockResolvedValue({
      message: 'Thanh toán thành công',
      paymentId: '56000000-0000-4000-8000-000000000001',
    }),
    auditPromotionViaFunction: jest.fn().mockResolvedValue({
      promotion_code: 'SUMMER2026',
      confirmed_bookings_count: 1,
    }),
    reconcileDailyPaymentsViaFunction: jest.fn().mockResolvedValue({
      reconcile_date: '2026-11-02',
      unbalanced_orders: 0,
    }),
  };

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      controllers: [BookingsController],
      providers: [
        {
          provide: BookingsService,
          useValue: mockBookingsService,
        },
      ],
    })
      .overrideGuard(JwtAuthGuard)
      .useValue({ canActivate: () => true })
      .overrideGuard(RolesGuard)
      .useValue({ canActivate: () => true })
      .compile();

    controller = module.get<BookingsController>(BookingsController);
    service = module.get<BookingsService>(BookingsService);
  });

  it('should be defined', () => {
    expect(controller).toBeDefined();
  });

  it('should call createBookingViaProcedure', async () => {
    const dto = {
      booking_code: 'BK2026000099',
      user_id: '11111111-1111-1111-1111-111111111101',
      showtime_id: 'a0000000-0000-0000-0000-000000000001',
      seat_ids: ['34000001-1111-4111-8111-000000001001'],
    };
    const res = await controller.createViaProcedure(dto);
    expect(res.bookingId).toBe('55000000-0000-4000-8000-000000000001');
    expect(service.createBookingViaProcedure).toHaveBeenCalledWith(dto);
  });

  it('should call updateBookingViaProcedure', async () => {
    const dto = { status: 'confirmed' };
    const res = await controller.updateViaProcedure(
      '55000000-0000-4000-8000-000000000008',
      dto,
    );
    expect(res.message).toContain('Cập nhật');
    expect(service.updateBookingViaProcedure).toHaveBeenCalledWith(
      '55000000-0000-4000-8000-000000000008',
      dto,
    );
  });

  it('should call deleteBookingViaProcedure', async () => {
    const res = await controller.deleteViaProcedure(
      '55000000-0000-4000-8000-000000000008',
    );
    expect(res.message).toContain('Xóa mềm');
    expect(service.deleteBookingViaProcedure).toHaveBeenCalledWith(
      '55000000-0000-4000-8000-000000000008',
    );
  });

  it('should call getBookingListViaProcedure', async () => {
    const query = { status: 'confirmed', search: 'BK2026' };
    const res = await controller.getBookingListViaProcedure(query);
    expect(res.results).toHaveLength(1);
    expect(res.totalItems).toBe(1);
    expect(service.getBookingListViaProcedure).toHaveBeenCalledWith(query);
  });

  it('should call addSeatToBooking and removeSeatFromBooking', async () => {
    const seatDto = {
      seat_id: '33333333-3333-4333-8333-333333333301',
    };
    const addRes = await controller.addSeatToBooking(
      '55000000-0000-4000-8000-000000000008',
      seatDto,
    );
    expect(addRes.ticketNo).toBe(1);
    await controller.removeSeatFromBooking(
      '55000000-0000-4000-8000-000000000008',
      1,
    );
    expect(service.removeSeatFromBooking).toHaveBeenCalledWith(
      '55000000-0000-4000-8000-000000000008',
      1,
    );
  });

  it('should call addComboToBooking, removeComboFromBooking and createPaymentForBooking', async () => {
    await controller.addComboToBooking('55000000-0000-4000-8000-000000000008', {
      combo_id: '51111111-1111-4111-8111-111111111101',
      quantity: 1,
    });
    await controller.removeComboFromBooking(
      '55000000-0000-4000-8000-000000000008',
      '51111111-1111-4111-8111-111111111101',
    );
    const payRes = await controller.createPaymentForBooking(
      '55000000-0000-4000-8000-000000000008',
      { method: 'momo', amount: 155000, status: 'success' },
    );
    expect(payRes.paymentId).toBe('56000000-0000-4000-8000-000000000001');
  });

  it('should call getShowtimeRevenueReportViaProcedure', async () => {
    const query = { min_revenue: 0 };
    const res = await controller.getShowtimeRevenueViaProcedure(query);
    expect(res.results).toEqual([]);
    expect(res.totalItems).toBe(0);
    expect(service.getShowtimeRevenueReportViaProcedure).toHaveBeenCalledWith(
      query,
    );
  });

  it('should call auditPromotionViaFunction', async () => {
    const res = await controller.auditPromotionViaFunction(
      '52111111-1111-4111-8111-111111111101',
      { min_booking_amount: 0 },
    );
    expect(res.promotion_code).toBe('SUMMER2026');
    expect(service.auditPromotionViaFunction).toHaveBeenCalledWith(
      '52111111-1111-4111-8111-111111111101',
      0,
    );
  });

  it('should call reconcileDailyPaymentsViaFunction', async () => {
    const res = await controller.reconcileDailyPaymentsViaFunction({
      check_date: '2026-11-02',
      tolerance: 0.01,
    });
    expect(res.unbalanced_orders).toBe(0);
    expect(service.reconcileDailyPaymentsViaFunction).toHaveBeenCalledWith(
      '2026-11-02',
      0.01,
    );
  });
});
