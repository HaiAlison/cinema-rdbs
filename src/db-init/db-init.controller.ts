import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Post,
} from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { DbInitService } from './db-init.service';
import { DbInitDto } from './dto/db-init.dto';

@ApiTags('Database Init (SQL Bootstrap)')
@Controller('db')
export class DbInitController {
  constructor(private readonly dbInitService: DbInitService) {}

  @Public()
  @Post('init')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      'Khởi tạo tuần tự Schema, Stored Procedures, Triggers và Functions từ thư mục sql/ trong 1 transaction',
    description:
      'Chạy toàn bộ trong 1 PostgreSQL transaction (tự động ROLLBACK nếu có lỗi khi continueOnError=false): 01_schema (user -> cinema_room_seat -> movie -> showtime -> booking) trước để đảm bảo đủ bảng và khóa ngoại, sau đó mới chạy 03_procedures -> 04_triggers -> 05_functions (và tùy chọn 02_sample_data).',
  })
  initDatabase(@Body() dto: DbInitDto) {
    return this.dbInitService.initDatabase(dto);
  }

  @Public()
  @Get('status')
  @ApiOperation({
    summary:
      'Kiểm tra danh sách bảng, procedure, function, trigger hiện có trong PostgreSQL và thứ tự file init',
  })
  getStatus() {
    return this.dbInitService.getDatabaseStatus();
  }
}
