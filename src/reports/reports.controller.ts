import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../auth/decorators/roles.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { UserRole } from '../users/enums/user-role.enum';
import {
  OccupancyReportQueryDto,
  RevenueReportQueryDto,
  SummaryReportQueryDto,
} from './reports.dto';
import { ReportsService } from './reports.service';

@ApiTags('Reports (/reports)')
@ApiBearerAuth('Authorization')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.ADMIN)
@Controller('reports')
export class ReportsController {
  constructor(private readonly reportsService: ReportsService) {}

  /** The overview page is also open to staff, unlike the other reports. */
  @Get('overview')
  @Roles(UserRole.ADMIN, UserRole.STAFF)
  @ApiOperation({
    summary:
      'Số liệu trang tổng quan: doanh thu, số booking (tháng này so với tháng trước), phim đang chiếu, khách hàng',
  })
  overview() {
    return this.reportsService.overview();
  }

  @Get('revenue')
  @ApiOperation({
    summary:
      'Doanh thu theo cụm rạp × phim (lọc theo ngày đặt, HAVING doanh thu tối thiểu)',
  })
  revenue(@Query() query: RevenueReportQueryDto) {
    return this.reportsService.revenue(query);
  }

  @Get('summary')
  @ApiOperation({
    summary:
      'Doanh thu gom nhóm theo cụm rạp / phim / phòng / tháng (GROUP BY + HAVING)',
  })
  summary(@Query() query: SummaryReportQueryDto) {
    return this.reportsService.summary(query);
  }

  @Get('occupancy')
  @ApiOperation({
    summary: 'Tỉ lệ lấp đầy từng suất chiếu (ghế đã bán / sức chứa phòng)',
  })
  occupancy(@Query() query: OccupancyReportQueryDto) {
    return this.reportsService.occupancy(query);
  }
}
