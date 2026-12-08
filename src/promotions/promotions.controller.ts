import { Controller, Get, ParseUUIDPipe, Query } from '@nestjs/common';
import { ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { PromotionsService } from './promotions.service';

@ApiTags('Promotions (/promotions)')
@Controller('promotions')
export class PromotionsController {
  constructor(private readonly promotionsService: PromotionsService) {}

  @Public()
  @Get('available')
  @ApiOperation({
    summary:
      'Khuyến mãi đang chạy; truyền booking_id để ước tính số tiền giảm và điều kiện áp dụng cho đơn',
  })
  @ApiQuery({ name: 'booking_id', required: false })
  listAvailable(
    @Query('booking_id', new ParseUUIDPipe({ optional: true })) bookingId?: string,
  ) {
    return this.promotionsService.listAvailable(bookingId);
  }
}
