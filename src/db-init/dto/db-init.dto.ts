import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsArray, IsBoolean, IsIn, IsOptional } from 'class-validator';

export const SQL_MODULE_NAMES = [
  'user',
  'cinema_room_seat',
  'movie',
  'showtime',
  'booking',
] as const;

export type SqlModuleName = (typeof SQL_MODULE_NAMES)[number];

const toOptionalBoolean = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null || value === '') return undefined;
  if (typeof value === 'boolean') return value;
  if (value === 'true') return true;
  if (value === 'false') return false;
  return value;
};

export class DbInitDto {
  @ApiPropertyOptional({
    description:
      'Chạy các file 01_*_schema.sql theo thứ tự phụ thuộc khóa ngoại',
    default: true,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  includeSchema?: boolean = true;

  @ApiPropertyOptional({
    description: 'Chạy các file 03_*_procedures.sql (Stored Procedures)',
    default: true,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  includeProcedures?: boolean = true;

  @ApiPropertyOptional({
    description: 'Chạy các file 04_*_triggers.sql (Triggers)',
    default: true,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  includeTriggers?: boolean = true;

  @ApiPropertyOptional({
    description: 'Chạy các file 05_*_functions.sql (Functions)',
    default: true,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  includeFunctions?: boolean = true;

  @ApiPropertyOptional({
    description: 'Chạy thêm các file 02_*_sample_data.sql (Dữ liệu mẫu)',
    default: false,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  includeSampleData?: boolean = false;

  @ApiPropertyOptional({
    description:
      'Tiếp tục chạy các file còn lại nếu có 1 file lỗi và trả về báo cáo chi tiết từng file',
    default: false,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  continueOnError?: boolean = false;

  @ApiPropertyOptional({
    description:
      'Chỉ định danh sách module muốn nạp (vẫn tự sắp xếp theo đúng thứ tự phụ thuộc)',
    enum: SQL_MODULE_NAMES,
    isArray: true,
    example: SQL_MODULE_NAMES,
  })
  @IsOptional()
  @IsArray()
  @IsIn(SQL_MODULE_NAMES, { each: true })
  modules?: SqlModuleName[];
}
