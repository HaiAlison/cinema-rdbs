import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsBoolean, IsEnum, IsIn, IsOptional, IsString } from 'class-validator';
import { EUserRole } from 'src/entities/user.entity';
import { CommonDto } from 'src/utils/common/dto';

export const USER_SORT_COLUMNS = [
  'name',
  'created_at',
  'cgv_points',
  'total_spent',
  'last_booking_at',
] as const;

export class ListUsersDto extends CommonDto {
  @ApiPropertyOptional({ enum: EUserRole })
  @IsOptional()
  @IsEnum(EUserRole)
  role?: EUserRole;

  /** Query strings arrive as "true"/"false". */
  @ApiPropertyOptional()
  @IsOptional()
  @Transform(({ value }) =>
    value === 'true' || value === true ? true : value === 'false' || value === false ? false : value,
  )
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ enum: ['standard', 'vip', 'vvip'] })
  @IsOptional()
  @IsIn(['standard', 'vip', 'vvip'])
  tier?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsString()
  province?: string;

  @ApiPropertyOptional({ enum: USER_SORT_COLUMNS })
  @IsOptional()
  @IsIn(USER_SORT_COLUMNS as unknown as string[])
  sort_by?: (typeof USER_SORT_COLUMNS)[number];

  @ApiPropertyOptional({ enum: ['ASC', 'DESC'] })
  @IsOptional()
  @Transform(({ value }) => (typeof value === 'string' ? value.toUpperCase() : value))
  @IsIn(['ASC', 'DESC'])
  sort_dir?: 'ASC' | 'DESC';
}
