import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayNotEmpty,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Min,
  ValidateNested,
} from 'class-validator';
import {
  DEFAULT_LIMIT_NUMBER,
  DEFAULT_PAGE_NUMBER,
} from '../../utils/common/constant';

const emptyToUndefined = ({ value }: { value: unknown }) =>
  value === '' || value === null ? undefined : value;

export class CreateBookingProcedureDto {
  @ApiProperty({ example: 'BK2026000099' })
  @IsString()
  @IsNotEmpty()
  booking_code: string;

  @ApiProperty({ example: '11111111-1111-1111-1111-111111111101' })
  @IsUUID()
  user_id: string;

  @ApiProperty({ example: 'a0000000-0000-0000-0000-000000000001' })
  @IsUUID()
  showtime_id: string;

  @ApiPropertyOptional({
    example: ['34000001-1111-4111-8111-000000001001'],
    type: [String],
    description:
      'Danh sách seat_id cần đặt ngay khi tạo đơn; nếu truyền sẽ tự tính ticket_total từ showtime.base_price + seat_type.surcharge và tạo booking_detail',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsArray()
  @ArrayNotEmpty()
  @ArrayUnique()
  @IsUUID('all', { each: true })
  seat_ids?: string[];

  @ApiPropertyOptional({
    example: 0,
    default: 0,
    description:
      'Tổng tiền vé nhập tay (chỉ dùng khi không truyền seat_ids; nếu có seat_ids thì DB tự tính từ suất chiếu & hạng ghế)',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  ticket_total?: number;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  combo_total?: number;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discount_amount?: number;

  @ApiPropertyOptional({ example: '52211111-1111-4111-8111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  promotion_id?: string;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  points_used?: number;

  @ApiPropertyOptional({ example: null })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  invoice_receiver_id?: string;
}

export class UpdateBookingProcedureDto {
  @ApiPropertyOptional({
    example: 'confirmed',
    enum: ['pending', 'confirmed', 'cancelled', 'expired', 'refunded'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['pending', 'confirmed', 'cancelled', 'expired', 'refunded'])
  status?: string;

  @ApiPropertyOptional({ example: '52111111-1111-4111-8111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  promotion_id?: string;

  @ApiPropertyOptional({ example: false, default: false })
  @IsOptional()
  @Transform(({ value }) => {
    if (value === undefined || value === null || value === '') return undefined;
    if (value === true || value === 'true') return true;
    if (value === false || value === 'false') return false;
    return value;
  })
  @IsBoolean()
  clear_promotion?: boolean;

  @ApiPropertyOptional({ example: 50000 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discount_amount?: number;

  @ApiPropertyOptional({ example: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  points_used?: number;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  expire_at?: string;
}

export class QueryBookingListProcedureDto {
  @ApiPropertyOptional({ example: '11111111-1111-1111-1111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  user_id?: string;

  @ApiPropertyOptional({
    example: 'confirmed',
    enum: ['pending', 'confirmed', 'cancelled', 'expired', 'refunded'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional({ example: 'BK2026' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  search?: string;

  @ApiPropertyOptional({
    example: 'booking_time',
    enum: [
      'created_at',
      'booking_time',
      'final_amount',
      'booking_code',
      'show_time',
    ],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn([
    'created_at',
    'booking_time',
    'final_amount',
    'booking_code',
    'show_time',
  ])
  sort_by?: string;

  @ApiPropertyOptional({ example: 'DESC', enum: ['ASC', 'DESC'] })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['ASC', 'DESC', 'asc', 'desc'])
  sort_dir?: string;

  @ApiPropertyOptional({
    default: DEFAULT_PAGE_NUMBER,
    description: 'Số trang (bắt đầu từ 1)',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'offset phải là số nguyên' })
  @Min(1, { message: 'offset phải lớn hơn hoặc bằng 1' })
  offset?: number;

  @ApiPropertyOptional({
    default: DEFAULT_LIMIT_NUMBER,
    description: 'Số bản ghi mỗi trang',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'limit phải là số nguyên' })
  @Min(1, { message: 'limit phải lớn hơn hoặc bằng 1' })
  limit?: number;
}

export class QueryShowtimeRevenueDto {
  @ApiPropertyOptional({ example: '2026-01-01T00:00:00+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  from_date?: string;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  to_date?: string;

  @ApiPropertyOptional({ example: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_revenue?: number;

  @ApiPropertyOptional({ example: 'Mai' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  movie_name?: string;

  @ApiPropertyOptional({
    default: DEFAULT_PAGE_NUMBER,
    description: 'Số trang (bắt đầu từ 1)',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'offset phải là số nguyên' })
  @Min(1, { message: 'offset phải lớn hơn hoặc bằng 1' })
  offset?: number;

  @ApiPropertyOptional({
    default: DEFAULT_LIMIT_NUMBER,
    description: 'Số bản ghi mỗi trang',
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt({ message: 'limit phải là số nguyên' })
  @Min(1, { message: 'limit phải lớn hơn hoặc bằng 1' })
  limit?: number;
}

export class AuditPromotionQueryDto {
  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_booking_amount?: number;
}

export class ReconcileDailyPaymentsQueryDto {
  @ApiProperty({ example: '2026-11-02' })
  @IsDateString()
  check_date: string;

  @ApiPropertyOptional({ example: 0.01, default: 0.01 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  tolerance?: number;
}

export class AddBookingSeatDto {
  @ApiProperty({ example: '33333333-3333-4333-8333-333333333301' })
  @IsUUID()
  seat_id: string;
}

export class AddBookingSeatsDto {
  @ApiProperty({ type: [AddBookingSeatDto] })
  @IsArray()
  @ArrayNotEmpty()
  @ValidateNested({ each: true })
  @Type(() => AddBookingSeatDto)
  seats: AddBookingSeatDto[];
}

export class AddBookingComboDto {
  @ApiProperty({ example: '51111111-1111-4111-8111-111111111101' })
  @IsUUID()
  combo_id: string;

  @ApiProperty({ example: 1, default: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  quantity: number;
}

export class CreateBookingPaymentDto {
  @ApiProperty({
    example: 'momo',
    enum: [
      'credit_card',
      'momo',
      'zalopay',
      'vnpay',
      'banking',
      'cgv_giftcard',
      'cgv_point',
      'cash',
      'shopeepay',
    ],
  })
  @IsIn([
    'credit_card',
    'momo',
    'zalopay',
    'vnpay',
    'banking',
    'cgv_giftcard',
    'cgv_point',
    'cash',
    'shopeepay',
  ])
  method: string;

  @ApiProperty({ example: 180000 })
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  amount: number;

  @ApiPropertyOptional({
    example: 'success',
    enum: ['pending', 'success', 'failed'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['pending', 'success', 'failed'])
  status?: string;

  @ApiPropertyOptional({ example: 'MOMO' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  provider?: string;

  @ApiPropertyOptional({ example: 'MOMO_TXN_DEMO_001' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  transaction_id?: string;

  @ApiPropertyOptional({ example: 'POS-SVH-20261203-001' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  receipt_no?: string;
}

/**
 * Body của POST /bookings/:id/invoice (gọi sp_issue_booking_invoice).
 * Gửi `receiver_id` để dùng thông tin xuất hoá đơn đã lưu, HOẶC gửi thông tin mới
 * (`billing_address`, `billing_email`, và `tax_code` + `company_name` + `representative`
 * nếu là hoá đơn doanh nghiệp). Mọi kiểm tra nghiệp vụ nằm trong procedure.
 */
export class IssueBookingInvoiceDto {
  @ApiPropertyOptional({
    example: '7b000001-0000-4000-8000-000000000001',
    description: 'Thông tin xuất hoá đơn đã lưu của khách',
  })
  @IsOptional()
  @IsUUID('all', { message: 'receiver_id phải là UUID hợp lệ' })
  receiver_id?: string;

  @ApiPropertyOptional({ example: '15 Nguyễn Thị Minh Khai, Quận 1, TP.HCM' })
  @IsOptional()
  @IsString()
  billing_address?: string;

  @ApiPropertyOptional({ example: 'ketoan@congty.vn' })
  @IsOptional()
  @IsString()
  billing_email?: string;

  @ApiPropertyOptional({
    example: '0315556677',
    description: 'Mã số thuế; để trống nếu xuất hoá đơn cá nhân',
  })
  @IsOptional()
  @IsString()
  tax_code?: string;

  @ApiPropertyOptional({
    example: 'Công ty TNHH Sự kiện Hoa Sen',
    description: 'Bắt buộc khi mã số thuế chưa có trên hệ thống',
  })
  @IsOptional()
  @IsString()
  company_name?: string;

  @ApiPropertyOptional({
    example: 'Đặng Thu Trang',
    description: 'Bắt buộc khi mã số thuế chưa có trên hệ thống',
  })
  @IsOptional()
  @IsString()
  representative?: string;
}
