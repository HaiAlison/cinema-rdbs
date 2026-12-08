import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { EntityManager, Repository } from 'typeorm';
import { BookingEntity } from '../entities/booking.entity';
import {
  DEFAULT_LIMIT_NUMBER,
  DEFAULT_PAGE_NUMBER,
} from '../utils/common/constant';
import { PaginationResponse } from '../utils/common/interface';
import {
  AddBookingComboDto,
  AddBookingSeatDto,
  CreateBookingPaymentDto,
  CreateBookingProcedureDto,
  IssueBookingInvoiceDto,
  QueryBookingListProcedureDto,
  QueryShowtimeRevenueDto,
  UpdateBookingProcedureDto,
} from './dto/booking-procedure.dto';

@Injectable()
export class BookingsService {
  private readonly logger = new Logger(BookingsService.name);

  constructor(
    @InjectRepository(BookingEntity)
    private readonly bookingRepository: Repository<BookingEntity>,
  ) {}

  private handleDatabaseError(context: string, error: any): never {
    const rawMessage: string =
      error?.driverError?.message ||
      error?.message ||
      'Lỗi cơ sở dữ liệu không xác định';
    this.logger.error(`${context}: ${rawMessage}`);

    if (rawMessage.startsWith('Không tìm thấy')) {
      throw new NotFoundException(rawMessage);
    }

    const badRequestPrefixes = [
      'Lỗi nhập liệu:',
      'Lỗi số tiền:',
      'Lỗi điểm thưởng:',
      'Lỗi tham số:',
      'Lỗi khoảng ngày:',
      'Tham số lọc không hợp lệ:',
      'Lỗi chiết khấu:',
      'Giảm giá vượt trần:',
      'Chưa đạt đơn tối thiểu:',
      'Chuyển trạng thái không hợp lệ:',
      'Chính sách không hoàn hủy:',
      'VI PHẠM ĐỘ TUỔI:',
      'VI PHẠM QUY TẮC',
      'Quá hạn giữ chỗ:',
      'Lỗi thanh toán:',
      'Lỗi thời gian:',
      'Không thể thêm/kích hoạt',
      'SAI PHÒNG CHIẾU:',
      'Khuyến mãi không hợp lệ:',
      'Hết hiệu lực:',
      'Suất chiếu không khả dụng:',
      'Lỗi hội viên:',
      'Không đủ điều kiện khuyến mãi',
      'Lỗi hoá đơn:',
    ];

    if (badRequestPrefixes.some((prefix) => rawMessage.startsWith(prefix))) {
      throw new BadRequestException(rawMessage);
    }

    throw new ConflictException(rawMessage);
  }

  // ===========================================================================
  // BTL2 MỤC 2.1 & 3.1: GỌI STORED PROCEDURES INSERT / UPDATE / SOFT DELETE
  // ===========================================================================

  async createBookingViaProcedure(dto: CreateBookingProcedureDto): Promise<{
    message: string;
    bookingId: string | null;
    ticketTotal?: number;
    comboTotal?: number;
    discountAmount?: number;
    finalAmount?: number;
    tickets?: Array<{
      ticketNo: number;
      seatId: string;
      seatLabel: string;
      seatType: string | null;
      price: number;
      qrcode: string;
    }>;
  }> {
    try {
      const seatIds = dto.seat_ids?.length ? dto.seat_ids : null;
      const rows = await this.bookingRepository.query(
        `CALL public.sp_insert_booking($1, $2, $3, $4, $5, $6, $7, $8, $9, $10::UUID[], NULL)`,
        [
          dto.booking_code,
          dto.user_id,
          dto.showtime_id,
          dto.ticket_total ?? 0,
          dto.combo_total ?? 0,
          dto.discount_amount ?? 0,
          dto.promotion_id || null,
          dto.points_used ?? 0,
          dto.invoice_receiver_id || null,
          seatIds,
        ],
      );
      const bookingId: string | null = rows?.[0]?.p_new_booking_id ?? null;

      let summary:
        | {
            ticket_total: string | number;
            combo_total: string | number;
            discount_amount: string | number;
            final_amount: string | number;
          }
        | undefined;
      let ticketRows: Array<{
        ticket_no: number;
        seat_id: string;
        seat_label: string;
        seat_type: string | null;
        price: string | number;
        qrcode: string;
      }> = [];

      if (bookingId) {
        const bookingSummaryRows = await this.bookingRepository.query(
          `SELECT ticket_total, combo_total, discount_amount, final_amount
           FROM public.booking
           WHERE id = $1 AND deleted_at IS NULL`,
          [bookingId],
        );
        summary = bookingSummaryRows?.[0];

        if (seatIds) {
          ticketRows =
            (await this.bookingRepository.query(
              `SELECT ticket_no, seat_id, seat_label, seat_type, price, qrcode
               FROM public.booking_detail
               WHERE booking_id = $1 AND deleted_at IS NULL
               ORDER BY ticket_no ASC`,
              [bookingId],
            )) ?? [];
        }
      }

      return {
        message: `Tạo đơn đặt vé "${dto.booking_code}" thành công qua Stored Procedure`,
        bookingId,
        ...(summary
          ? {
              ticketTotal: Number(summary.ticket_total),
              comboTotal: Number(summary.combo_total),
              discountAmount: Number(summary.discount_amount),
              finalAmount: Number(summary.final_amount),
            }
          : {}),
        ...(seatIds
          ? {
              tickets: ticketRows.map((row) => ({
                ticketNo: Number(row.ticket_no),
                seatId: row.seat_id,
                seatLabel: row.seat_label,
                seatType: row.seat_type,
                price: Number(row.price),
                qrcode: row.qrcode,
              })),
            }
          : {}),
      };
    } catch (error) {
      this.handleDatabaseError('sp_insert_booking', error);
    }
  }

  async updateBookingViaProcedure(
    id: string,
    dto: UpdateBookingProcedureDto,
  ): Promise<{ message: string }> {
    try {
      await this.bookingRepository.query(
        `CALL public.sp_update_booking($1, $2, $3, $4, $5, $6, $7)`,
        [
          id,
          dto.status || null,
          dto.promotion_id || null,
          dto.clear_promotion ?? false,
          dto.discount_amount ?? null,
          dto.points_used ?? null,
          dto.expire_at || null,
        ],
      );
      return {
        message: `Cập nhật đơn đặt vé ${id} thành công qua Stored Procedure`,
      };
    } catch (error) {
      this.handleDatabaseError('sp_update_booking', error);
    }
  }

  async deleteBookingViaProcedure(id: string): Promise<{ message: string }> {
    try {
      await this.bookingRepository.query(`CALL public.sp_delete_booking($1)`, [
        id,
      ]);
      return {
        message: `Xóa mềm đơn đặt vé ${id} thành công qua Stored Procedure (deleted_at = now())`,
      };
    } catch (error) {
      this.handleDatabaseError('sp_delete_booking', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.3 & 3.2: GỌI STORED PROCEDURES TRUY VẤN DỮ LIỆU (REFCURSOR)
  // ===========================================================================

  private paginateRows<T>(
    allRows: T[],
    query: { offset?: number; limit?: number },
  ): PaginationResponse<T> {
    const offset =
      query.offset && query.offset >= 1 ? query.offset : DEFAULT_PAGE_NUMBER;
    const limit =
      query.limit && query.limit >= 1 ? query.limit : DEFAULT_LIMIT_NUMBER;
    const skip = (offset - 1) * limit;
    const totalItems = allRows.length;
    return {
      results: allRows.slice(skip, skip + limit),
      offset,
      limit,
      totalItems,
      totalPages: Math.ceil(totalItems / limit),
    };
  }

  async getBookingListViaProcedure(
    query: QueryBookingListProcedureDto,
  ): Promise<PaginationResponse<any>> {
    try {
      const rows = await this.bookingRepository.manager.transaction(
        async (manager) => {
          await manager.query(
            `CALL public.sp_get_user_booking_history($1, $2, $3, $4, $5, 'cur_booking_history')`,
            [
              query.user_id || null,
              query.status || null,
              query.search || null,
              query.sort_by || 'created_at',
              (query.sort_dir || 'DESC').toUpperCase(),
            ],
          );
          return await manager.query(`FETCH ALL FROM "cur_booking_history"`);
        },
      );
      return this.paginateRows(rows, query);
    } catch (error) {
      this.handleDatabaseError('sp_get_user_booking_history', error);
    }
  }

  async getShowtimeRevenueReportViaProcedure(
    query: QueryShowtimeRevenueDto,
  ): Promise<PaginationResponse<any>> {
    try {
      const rows = await this.bookingRepository.manager.transaction(
        async (manager) => {
          await manager.query(
            `CALL public.sp_report_showtime_revenue($1, $2, $3, $4, 'cur_showtime_revenue')`,
            [
              query.from_date || null,
              query.to_date || null,
              query.min_revenue ?? 0,
              query.movie_name || null,
            ],
          );
          return await manager.query(`FETCH ALL FROM "cur_showtime_revenue"`);
        },
      );
      return this.paginateRows(rows, query);
    } catch (error) {
      this.handleDatabaseError('sp_report_showtime_revenue', error);
    }
  }

  // ===========================================================================
  // KÍCH HOẠT NGHIỆP VỤ CHỌN GHẾ (EERD), CHỌN COMBO & THANH TOÁN (TEAM_REMINDER)
  // ===========================================================================

  async addSeatToBooking(bookingId: string, dto: AddBookingSeatDto) {
    const [seat] = await this.addSeatsToBooking(bookingId, [dto]);
    return seat;
  }

  async addSeatsToBooking(
    bookingId: string,
    seats: AddBookingSeatDto[],
  ): Promise<Array<{ message: string; ticketNo: number; price: number }>> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [booking] = await manager.query(
          `SELECT b.booking_code, st.base_price
           FROM public.booking b
           JOIN public.showtime st ON st.id = b.showtime_id
           WHERE b.id = $1 AND st.deleted_at IS NULL`,
          [bookingId],
        );
        if (!booking) {
          throw new NotFoundException(
            `Không tìm thấy suất chiếu của đơn đặt vé ${bookingId}`,
          );
        }

        const [{ next_no: nextTicketNo }] = await manager.query(
          `SELECT COALESCE(MAX(ticket_no), 0) + 1 AS next_no
           FROM public.booking_detail
           WHERE booking_id = $1`,
          [bookingId],
        );
        const addedSeats = [];

        for (const [index, seat] of seats.entries()) {
          const [seatInfo] = await manager.query(
            `SELECT s."row", s.col, st_type.code::TEXT AS seat_type, st_type.surcharge
             FROM public.seat s
             JOIN public.seat_type st_type ON st_type.id = s.seat_type_id
             WHERE s.id = $1 AND s.deleted_at IS NULL`,
            [seat.seat_id],
          );
          const seatLabel = seatInfo
            ? `${seatInfo.row}${seatInfo.col}`
            : seat.seat_id;
          const seatType = seatInfo?.seat_type ?? null;
          const price =
            Number(booking.base_price) + Number(seatInfo?.surcharge ?? 0);
          const ticketNo = Number(nextTicketNo) + index;
          const qrcode = `QR-${booking.booking_code}-${ticketNo}`;

          await manager.query(
            `INSERT INTO public.booking_detail (
               booking_id, ticket_no, seat_id, seat_label, seat_type, price, status, qrcode
             ) VALUES ($1, $2, $3, $4, $5, $6, 'active', $7)`,
            [
              bookingId,
              ticketNo,
              seat.seat_id,
              seatLabel,
              seatType,
              price,
              qrcode,
            ],
          );
          addedSeats.push({
            message: `Đã thêm ghế ${seatLabel} (vé #${ticketNo}) và Trigger đã tính lại tổng tiền đơn`,
            ticketNo,
            price,
          });
        }

        return addedSeats;
      });
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('addSeatsToBooking', error);
    }
  }

  private async withPendingBooking<T>(
    bookingId: string,
    action: (manager: EntityManager) => Promise<T>,
  ): Promise<T> {
    return this.bookingRepository.manager.transaction(async (manager) => {
      const [booking] = await manager.query(
        `SELECT status, booking_code
         FROM public.booking
         WHERE id = $1 AND deleted_at IS NULL
         FOR UPDATE`,
        [bookingId],
      );
      if (!booking) {
        throw new NotFoundException(`Không tìm thấy đơn đặt vé ${bookingId}`);
      }
      if (booking.status !== 'pending') {
        throw new BadRequestException(
          `Đơn "${booking.booking_code}" đang ở trạng thái "${booking.status}", chỉ được thay đổi ghế hoặc combo khi đang "pending"!`,
        );
      }
      return action(manager);
    });
  }

  async removeSeatFromBooking(
    bookingId: string,
    ticketNo: number,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [rows] = await manager.query(
          `UPDATE public.booking_detail
           SET status = 'cancelled', deleted_at = now(), updated_at = now()
           WHERE booking_id = $1 AND ticket_no = $2 AND deleted_at IS NULL
           RETURNING seat_id, seat_label`,
          [bookingId, ticketNo],
        );
        const [ticket] = rows;
        if (!ticket) {
          throw new NotFoundException(
            `Không tìm thấy vé #${ticketNo} trong đơn ${bookingId}`,
          );
        }

        const [seatInfo] = await manager.query(
          `SELECT "row", col FROM public.seat WHERE id = $1`,
          [ticket.seat_id],
        );
        const label = seatInfo
          ? `${seatInfo.row}-${seatInfo.col}`
          : ticket.seat_label || ticket.seat_id;

        return {
          message: `Đã xóa mềm vé #${ticketNo} (ghế ${label}) và Trigger đã tính lại tổng tiền đơn`,
        };
      });
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('removeSeatFromBooking', error);
    }
  }

  async addComboToBooking(
    bookingId: string,
    dto: AddBookingComboDto,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [combo] = await manager.query(
          `SELECT name, unit_price, status
           FROM public.combo
           WHERE id = $1 AND deleted_at IS NULL`,
          [dto.combo_id],
        );
        if (!combo) {
          throw new NotFoundException(`Không tìm thấy combo ${dto.combo_id}`);
        }
        if (combo.status !== 'active') {
          throw new BadRequestException(
            `Combo "${combo.name}" hiện đang tạm ngưng bán!`,
          );
        }

        const unitPrice = Number(combo.unit_price);
        await manager.query(
          `INSERT INTO public.booking_combo (booking_id, combo_id, quantity, unit_price, subtotal)
           VALUES ($1, $2, $3, $4, $5)
           ON CONFLICT (booking_id, combo_id) DO UPDATE
           SET quantity = CASE
                            WHEN public.booking_combo.deleted_at IS NULL
                              THEN public.booking_combo.quantity + EXCLUDED.quantity
                            ELSE EXCLUDED.quantity
                          END,
               unit_price = EXCLUDED.unit_price,
               subtotal = (CASE
                             WHEN public.booking_combo.deleted_at IS NULL
                               THEN public.booking_combo.quantity + EXCLUDED.quantity
                             ELSE EXCLUDED.quantity
                           END) * EXCLUDED.unit_price,
               deleted_at = NULL,
               updated_at = now()`,
          [
            bookingId,
            dto.combo_id,
            dto.quantity,
            unitPrice,
            dto.quantity * unitPrice,
          ],
        );

        return {
          message: `Đã thêm ${dto.quantity}x "${combo.name}" vào đơn; Trigger dẫn xuất đã cập nhật combo_total & final_amount`,
        };
      });
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('addComboToBooking', error);
    }
  }

  async removeComboFromBooking(
    bookingId: string,
    comboId: string,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [, affected] = await manager.query(
          `UPDATE public.booking_combo
           SET deleted_at = now(), updated_at = now()
           WHERE booking_id = $1 AND combo_id = $2 AND deleted_at IS NULL`,
          [bookingId, comboId],
        );
        if (!affected) {
          throw new NotFoundException('Không tìm thấy combo này trong đơn!');
        }

        return {
          message:
            'Đã xóa mềm combo khỏi đơn và Trigger đã tính lại tổng tiền đơn',
        };
      });
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('removeComboFromBooking', error);
    }
  }

  async createPaymentForBooking(
    bookingId: string,
    dto: CreateBookingPaymentDto,
  ): Promise<{ message: string; paymentId: string }> {
    try {
      return await this.bookingRepository.manager.transaction(
        async (manager) => {
          const rows = await manager.query(
            `SELECT id, booking_code, status, final_amount FROM public.booking WHERE id = $1 AND deleted_at IS NULL FOR UPDATE`,
            [bookingId],
          );
          if (!rows.length) {
            throw new NotFoundException(
              `Không tìm thấy đơn đặt vé ${bookingId}`,
            );
          }
          const booking = rows[0];
          if (booking.status !== 'pending') {
            throw new BadRequestException(
              `Đơn "${booking.booking_code}" đang ở trạng thái "${booking.status}", chỉ thanh toán được đơn "pending"!`,
            );
          }

          const payStatus = dto.status || 'success';
          const paidAt = payStatus === 'success' ? new Date() : null;

          const paymentRows = await manager.query(
            `INSERT INTO public.payment (booking_id, method, amount, status, paid_at)
             VALUES ($1, $2, $3, $4, $5)
             RETURNING id`,
            [bookingId, dto.method, dto.amount, payStatus, paidAt],
          );
          const paymentId: string = paymentRows[0].id;

          if (dto.method === 'cash') {
            const receiptNo = dto.receipt_no || `POS-${Date.now()}`;
            await manager.query(
              `INSERT INTO public.offline_payment (payment_id, receipt_no) VALUES ($1, $2)`,
              [paymentId, receiptNo],
            );
          } else {
            const provider = dto.provider || dto.method.toUpperCase();
            const txnId = dto.transaction_id || `${provider}_${Date.now()}`;
            await manager.query(
              `INSERT INTO public.online_payment (payment_id, provider, transaction_id, gateway_response)
               VALUES ($1, $2, $3, $4)`,
              [
                paymentId,
                provider,
                txnId,
                JSON.stringify({ status: payStatus, method: dto.method }),
              ],
            );
          }

          if (payStatus === 'success') {
            await manager.query(
              `CALL public.sp_update_booking($1, 'confirmed', NULL, false, NULL, NULL, NULL)`,
              [bookingId],
            );
          }

          return {
            paymentId,
            message:
              payStatus === 'success'
                ? `Thanh toán thành công qua ${dto.method}; đơn "${booking.booking_code}" đã chuyển sang confirmed!`
                : `Đã ghi nhận giao dịch thanh toán (${payStatus}) qua ${dto.method}`,
          };
        },
      );
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('createPaymentForBooking', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.4 & 3.3: GỌI FUNCTIONS TÍNH TOÁN (CURSOR & LOOP)
  // ===========================================================================

  async auditPromotionViaFunction(
    promotionId: string,
    minBookingAmount = 0,
  ): Promise<any> {
    try {
      const result = await this.bookingRepository.query(
        `SELECT * FROM public.fn_audit_promotion_discount_impact($1, $2)`,
        [promotionId, minBookingAmount],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDatabaseError('fn_audit_promotion_discount_impact', error);
    }
  }

  async reconcileDailyPaymentsViaFunction(
    checkDate: string,
    tolerance = 0.01,
  ): Promise<any> {
    try {
      const result = await this.bookingRepository.query(
        `SELECT * FROM public.fn_reconcile_daily_booking_payments($1::DATE, $2)`,
        [checkDate, tolerance],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDatabaseError('fn_reconcile_daily_booking_payments', error);
    }
  }

  // ===========================================================================
  // CHI TIẾT MỘT ĐƠN: thông tin đơn + vé (booking_detail) + combo + thanh toán
  // ===========================================================================

  async getBookingDetail(id: string) {
    try {
      const manager = this.bookingRepository.manager;
      const [booking] = await manager.query(
        `SELECT b.id, b.booking_code, b.user_id,
                u.name AS customer_name, u.email AS customer_email, u.phone AS customer_phone,
                b.showtime_id, st.start_time AS show_time, st.end_time AS show_end_time,
                st.language, st.subtitle_type::TEXT AS subtitle_type,
                m.id AS movie_id, m.title AS movie_title, m.age_rating, m.poster_url,
                m.duration_minutes,
                r.name AS room_name, r.room_type::TEXT AS room_type,
                c.name AS cinema_name, c.address AS cinema_address,
                b.promotion_id, p.code AS promotion_code, p.name AS promotion_name,
                b.invoice_receiver_id, b.booking_time,
                ir.billing_address AS invoice_billing_address,
                ir.billing_email AS invoice_billing_email,
                ir.tax_code AS invoice_tax_code,
                cc.company_name AS invoice_company_name,
                cc.representative AS invoice_representative,
                b.ticket_total, b.combo_total, b.discount_amount, b.final_amount,
                b.points_used, b.points_earned, b.status::TEXT AS status,
                b.expire_at, b.confirmed_at, b.created_at, b.updated_at
         FROM public.booking b
         JOIN public.users u ON u.id = b.user_id
         JOIN public.showtime st ON st.id = b.showtime_id
         JOIN public.movie m ON m.id = st.movie_id
         JOIN public.room r ON r.id = st.room_id
         JOIN public.cinema c ON c.id = r.cinema_id
         LEFT JOIN public.promotion p ON p.id = b.promotion_id
         LEFT JOIN public.invoice_receiver ir ON ir.receiver_id = b.invoice_receiver_id
         LEFT JOIN public.corporate_client cc ON cc.tax_code = ir.tax_code
         WHERE b.id = $1::uuid AND b.deleted_at IS NULL`,
        [id],
      );
      if (!booking) {
        throw new NotFoundException(
          `Không tìm thấy: Đơn đặt vé với ID "${id}" không tồn tại hoặc đã bị xóa!`,
        );
      }

      const [tickets, combos, payments] = await Promise.all([
        manager.query(
          `SELECT bd.id, bd.ticket_no, bd.seat_id,
                  COALESCE(bd.seat_label, s."row" || s.col::TEXT) AS seat_label,
                  bd.seat_type, bd.price, bd.status::TEXT AS status, bd.qrcode
           FROM public.booking_detail bd
           LEFT JOIN public.seat s ON s.id = bd.seat_id
           WHERE bd.booking_id = $1::uuid AND bd.deleted_at IS NULL
           ORDER BY bd.ticket_no NULLS LAST, bd.created_at`,
          [id],
        ),
        manager.query(
          `SELECT bc.combo_id, cb.name, cb.image_url, bc.quantity, bc.unit_price, bc.subtotal
           FROM public.booking_combo bc
           JOIN public.combo cb ON cb.id = bc.combo_id
           WHERE bc.booking_id = $1::uuid AND bc.deleted_at IS NULL
           ORDER BY bc.created_at`,
          [id],
        ),
        manager.query(
          `SELECT pm.id, pm.amount, pm.method::TEXT AS method, pm.status::TEXT AS status,
                  pm.paid_at, pm.created_at,
                  CASE WHEN op.payment_id IS NOT NULL THEN 'online'
                       WHEN ofp.payment_id IS NOT NULL THEN 'offline' END AS channel,
                  op.provider, op.transaction_id, ofp.receipt_no
           FROM public.payment pm
           LEFT JOIN public.online_payment op ON op.payment_id = pm.id
           LEFT JOIN public.offline_payment ofp ON ofp.payment_id = pm.id
           WHERE pm.booking_id = $1::uuid AND pm.deleted_at IS NULL
           ORDER BY pm.created_at`,
          [id],
        ),
      ]);

      const {
        invoice_billing_address,
        invoice_billing_email,
        invoice_tax_code,
        invoice_company_name,
        invoice_representative,
        ...header
      } = booking;
      const invoice = booking.invoice_receiver_id
        ? {
            receiver_id: booking.invoice_receiver_id,
            billing_address: invoice_billing_address,
            billing_email: invoice_billing_email,
            tax_code: invoice_tax_code,
            company_name: invoice_company_name,
            representative: invoice_representative,
          }
        : null;

      return { ...header, invoice, tickets, combos, payments };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handleDatabaseError('getBookingDetail', error);
    }
  }

  // ===========================================================================
  // XUẤT HOÁ ĐƠN: GỌI STORED PROCEDURE sp_issue_booking_invoice
  // ===========================================================================

  /** Thông tin xuất hoá đơn đã lưu của khách đặt đơn này (để chọn lại nhanh). */
  async listInvoiceReceiversForBooking(bookingId: string) {
    try {
      const [booking] = await this.bookingRepository.manager.query(
        `SELECT user_id FROM public.booking WHERE id = $1::uuid AND deleted_at IS NULL`,
        [bookingId],
      );
      if (!booking) {
        throw new NotFoundException(
          `Không tìm thấy: Đơn đặt vé với ID "${bookingId}" không tồn tại hoặc đã bị xóa!`,
        );
      }
      return await this.bookingRepository.manager.query(
        `SELECT ir.receiver_id, ir.billing_address, ir.billing_email, ir.tax_code,
                cc.company_name, cc.representative
         FROM public.invoice_receiver ir
         LEFT JOIN public.corporate_client cc ON cc.tax_code = ir.tax_code
         WHERE ir.user_id = $1::uuid AND ir.deleted_at IS NULL
           AND (ir.tax_code IS NULL OR cc.deleted_at IS NULL)
         ORDER BY ir.created_at DESC`,
        [booking.user_id],
      );
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handleDatabaseError('listInvoiceReceiversForBooking', error);
    }
  }

  async issueInvoiceViaProcedure(
    bookingId: string,
    dto: IssueBookingInvoiceDto,
  ) {
    try {
      const rows = await this.bookingRepository.query(
        `CALL public.sp_issue_booking_invoice($1::uuid, $2::uuid, $3, $4, $5, $6, $7, NULL)`,
        [
          bookingId,
          dto.receiver_id || null,
          dto.billing_address || null,
          dto.billing_email || null,
          dto.tax_code || null,
          dto.company_name || null,
          dto.representative || null,
        ],
      );
      const receiverId: string | null = rows?.[0]?.p_receiver_out ?? null;
      const booking = await this.getBookingDetail(bookingId);
      return {
        message: `Đã xuất hoá đơn cho đơn "${booking.booking_code}".`,
        receiverId,
        booking,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handleDatabaseError('sp_issue_booking_invoice', error);
    }
  }
}
