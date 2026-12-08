import { Controller, Get, Query } from '@nestjs/common';
import { ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { CombosService } from './combos.service';

@ApiTags('Combos (/combos)')
@Controller('combos')
export class CombosController {
  constructor(private readonly combosService: CombosService) {}

  @Public()
  @Get()
  @ApiOperation({ summary: 'Danh sách combo bắp nước đang bán (dùng cho luồng đặt vé)' })
  @ApiQuery({
    name: 'search',
    required: false,
    description: 'Tên / mô tả combo, không phân biệt dấu',
  })
  list(@Query('search') search?: string) {
    return this.combosService.listActiveCombos(search);
  }
}
