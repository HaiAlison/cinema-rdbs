import { Controller, Get } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { CombosService } from './combos.service';

@ApiTags('Combos (/combos)')
@Controller('combos')
export class CombosController {
  constructor(private readonly combosService: CombosService) {}

  @Public()
  @Get()
  @ApiOperation({ summary: 'Danh sách combo bắp nước đang bán (dùng cho luồng đặt vé)' })
  list() {
    return this.combosService.listActiveCombos();
  }
}
