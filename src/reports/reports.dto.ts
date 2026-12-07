import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsUUID,
  Matches,
  Max,
  Min,
} from 'class-validator';

const DATE_REGEX = /^\d{4}-\d{2}-\d{2}$/;

const toOptionalNumber = ({ value }: { value: unknown }) =>
  value === undefined || value === null || value === ''
    ? undefined
    : Number(value);

const toOptionalString = ({ value }: { value: unknown }) =>
  typeof value === 'string' && value.trim() !== '' ? value.trim() : undefined;

/** Filters shared by every report: a date range (inclusive, Vietnam time) and a cinema. */
export class ReportFilterDto {
  @ApiPropertyOptional({
    example: '2026-12-01',
    description: 'Từ ngày (YYYY-MM-DD, tính cả ngày này)',
  })
  @IsOptional()
  @Transform(toOptionalString)
  @Matches(DATE_REGEX, { message: 'date_from phải có dạng YYYY-MM-DD' })
  date_from?: string;

  @ApiPropertyOptional({
    example: '2026-12-31',
    description: 'Đến ngày (YYYY-MM-DD, tính cả ngày này)',
  })
  @IsOptional()
  @Transform(toOptionalString)
  @Matches(DATE_REGEX, { message: 'date_to phải có dạng YYYY-MM-DD' })
  date_to?: string;

  @ApiPropertyOptional({ description: 'UUID cụm rạp' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsUUID('all', { message: 'cinema_id phải là UUID' })
  cinema_id?: string;
}

export class RevenueReportQueryDto extends ReportFilterDto {
  @ApiPropertyOptional({
    example: 500000,
    description: 'Chỉ giữ nhóm có doanh thu thuần ≥ giá trị này (HAVING)',
  })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber({}, { message: 'min_revenue phải là số' })
  @Min(0, { message: 'min_revenue không được âm' })
  min_revenue?: number;
}

export const REPORT_GROUP_BY = ['cinema', 'movie', 'room', 'month'] as const;
export type ReportGroupBy = (typeof REPORT_GROUP_BY)[number];

export class SummaryReportQueryDto extends RevenueReportQueryDto {
  @ApiPropertyOptional({ enum: REPORT_GROUP_BY, default: 'cinema' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsIn(REPORT_GROUP_BY, {
    message: 'group_by phải là cinema / movie / room / month',
  })
  group_by?: ReportGroupBy;
}

export class OccupancyReportQueryDto extends ReportFilterDto {
  @ApiPropertyOptional({
    example: 50,
    description: 'Chỉ giữ suất có tỉ lệ lấp đầy ≤ giá trị này (%)',
  })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber({}, { message: 'max_occupancy phải là số' })
  @Min(0)
  @Max(100)
  max_occupancy?: number;

  @ApiPropertyOptional({
    default: 100,
    description: 'Số suất chiếu tối đa trả về',
  })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsInt({ message: 'limit phải là số nguyên' })
  @Min(1)
  @Max(500)
  limit?: number;
}
