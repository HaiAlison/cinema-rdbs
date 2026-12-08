import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { ShowtimeEntity } from '../entities/showtime.entity';
import { ShowtimesService } from './showtimes.service';
import { ShowtimesController } from './showtimes.controller';
import { ShowtimeMaintenanceService } from './showtime-maintenance.service';

@Module({
  imports: [TypeOrmModule.forFeature([ShowtimeEntity])],
  controllers: [ShowtimesController],
  providers: [ShowtimesService, ShowtimeMaintenanceService],
  exports: [ShowtimesService],
})
export class ShowtimesModule {}
