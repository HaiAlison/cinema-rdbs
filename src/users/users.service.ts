import {
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { UserEntity } from '../entities/user.entity';
import { UserStatus } from './enums/user-status.enum';
import * as bcrypt from 'bcryptjs';
import { CreateUserDto } from './dto/create-user.dto';
import { UpdateUserDto } from './dto/update-user.dto';
import { ListUsersDto } from './dto/list-users.dto';
import {
  UserResponseDto,
} from './dto/user-response.dto';
import {
  DEFAULT_LIMIT_NUMBER,
  DEFAULT_PAGE_NUMBER,
} from '../utils/common/constant';
import { pagination } from '../utils/common/handle';
import { PaginationResponse } from 'src/utils/common/interface';

@Injectable()
export class UsersService {
  private readonly logger = new Logger(UsersService.name);

  constructor(
    @InjectRepository(UserEntity)
    private readonly userRepository: Repository<UserEntity>,
  ) {}

  async create(dto: CreateUserDto): Promise<UserResponseDto> {
    const normalizedEmail = dto.email.toLowerCase().trim();

    const existingUser = await this.userRepository.findOne({
      where: { email: normalizedEmail },
      withDeleted: true,
    });

    if (existingUser) {
      throw new ConflictException(
        `User with email ${dto.email} already exists`,
      );
    }

    const hashedPassword = await bcrypt.hash(dto.password, 10);

    const user = this.userRepository.create({
      name: dto.name.trim(),
      email: normalizedEmail,
      password: hashedPassword,
      role: dto.role,
      is_active: dto.is_active,
    });

    return await this.userRepository.save(user);
  }

  /**
   * Danh sách tài khoản kèm thẻ hội viên và thống kê đơn đã thanh toán.
   * Chỉ chọn cột an toàn: không bao giờ trả password / salt / refresh_token_hash.
   */
  async findAll(params: ListUsersDto): Promise<PaginationResponse<any>> {
    const page = Math.max(1, Number(params.offset) || DEFAULT_PAGE_NUMBER);
    const limit = Math.min(100, Math.max(1, Number(params.limit) || DEFAULT_LIMIT_NUMBER));

    const where: string[] = ['u.deleted_at IS NULL'];
    const args: unknown[] = [];
    const arg = (value: unknown) => {
      args.push(value);
      return `$${args.length}`;
    };

    if (params.search_string) {
      // Khong phan biet dau / hoa thuong: "khanh" khop "Hoàng Gia Khánh", email giu nguyen "@", "."
      const q = `public.fn_search_pattern(${arg(params.search_string)})`;
      where.push(
        `(public.fn_search_norm(u.name) LIKE ${q} OR public.fn_search_norm(u.email) LIKE ${q}` +
          ` OR public.fn_search_norm(u.phone) LIKE ${q} OR public.fn_search_norm(u.code) LIKE ${q})`,
      );
    }
    if (params.role) where.push(`u.role::TEXT = ${arg(params.role)}`);
    if (typeof params.is_active === 'boolean') where.push(`u.is_active = ${arg(params.is_active)}`);
    if (params.tier) where.push(`m.tier::TEXT = ${arg(params.tier)}`);
    if (params.province) where.push(`u.province ILIKE ${arg(`%${params.province.trim()}%`)}`);

    const sortColumn: Record<string, string> = {
      name: 'u.name',
      created_at: 'u.created_at',
      cgv_points: 'COALESCE(m.cgv_points, 0)',
      total_spent: 'COALESCE(st.total_spent, 0)',
      last_booking_at: 'st.last_booking_at',
    };
    const orderBy = sortColumn[params.sort_by ?? 'created_at'] ?? 'u.created_at';
    const orderDir = params.sort_dir === 'ASC' ? 'ASC' : 'DESC';

    const from = `
      FROM public.users u
      LEFT JOIN public.membership m ON m.user_id = u.id AND m.deleted_at IS NULL
      LEFT JOIN LATERAL (
        SELECT COUNT(*)::INT AS confirmed_bookings,
               COALESCE(SUM(b.final_amount), 0) AS total_spent,
               MAX(b.booking_time) AS last_booking_at
        FROM public.booking b
        WHERE b.user_id = u.id AND b.status = 'confirmed' AND b.deleted_at IS NULL
      ) st ON TRUE
      WHERE ${where.join(' AND ')}`;

    const [{ total }] = await this.userRepository.query(
      `SELECT COUNT(*)::INT AS total ${from}`,
      args,
    );
    const results = await this.userRepository.query(
      `SELECT u.id, u.code, u.name, u.email, u.phone, u.dob, u.province, u.sex, u.avatar,
              u.role::TEXT AS role, u.is_active, u.last_login, u.created_at, u.updated_at,
              m.id AS membership_id, m.member_code, m.tier::TEXT AS tier,
              COALESCE(m.cgv_points, 0) AS cgv_points,
              COALESCE(m.total_points_earned, 0) AS total_points_earned,
              m.tier_expiry_date,
              COALESCE(st.confirmed_bookings, 0) AS confirmed_bookings,
              COALESCE(st.total_spent, 0) AS total_spent,
              st.last_booking_at
       ${from}
       ORDER BY ${orderBy} ${orderDir} NULLS LAST, u.id
       LIMIT ${limit} OFFSET ${(page - 1) * limit}`,
      args,
    );
    return {
      results,
      totalItems: total,
      offset: page,
      limit,
      totalPages: Math.max(1, Math.ceil(total / limit)),
    };
  }

  private async selectSafeUser(id: string) {
    const [user] = await this.userRepository.query(
      `SELECT u.id, u.code, u.name, u.email, u.phone, u.dob, u.province, u.sex, u.avatar,
              u.role::TEXT AS role, u.is_active, u.last_login, u.created_at, u.updated_at
       FROM public.users u
       WHERE u.id::TEXT = $1 AND u.deleted_at IS NULL`,
      [id],
    );
    if (!user) throw new NotFoundException(`User with ID ${id} not found`);
    return user;
  }

  async getById(id: string): Promise<UserResponseDto> {
    return this.selectSafeUser(id);
  }

  /**
   * Hồ sơ khách hàng: thông tin tài khoản, thẻ hội viên, thống kê đơn theo trạng thái,
   * % voucher (fn_calculate_user_loyalty_voucher) và 20 giao dịch điểm gần nhất.
   */
  async getOverview(id: string) {
    const user = await this.selectSafeUser(id);
    const [memberships, stats, pointTransactions, voucher] = await Promise.all([
      this.userRepository.query(
        `SELECT id, member_code, tier::TEXT AS tier, cgv_points, total_points_earned,
                tier_expiry_date, is_active, created_at
         FROM public.membership WHERE user_id = $1::uuid AND deleted_at IS NULL`,
        [id],
      ),
      this.userRepository.query(
        `SELECT status::TEXT AS status, COUNT(*)::INT AS count,
                COALESCE(SUM(final_amount), 0) AS amount, MAX(booking_time) AS last_at
         FROM public.booking
         WHERE user_id = $1::uuid AND deleted_at IS NULL
         GROUP BY status`,
        [id],
      ),
      this.userRepository.query(
        `SELECT pt.id, pt.type::TEXT AS type, pt.points, pt.balance_after, pt.reference_id,
                pt.note, pt.expire_at, pt.created_at
         FROM public.point_transaction pt
         JOIN public.membership m ON m.id = pt.membership_id
         WHERE m.user_id = $1::uuid AND pt.deleted_at IS NULL
         ORDER BY pt.created_at DESC
         LIMIT 20`,
        [id],
      ),
      this.userRepository
        .query(`SELECT fn_calculate_user_loyalty_voucher($1::uuid) AS pct`, [id])
        .then((rows: Array<{ pct: string | null }>) => Number(rows[0]?.pct ?? 0))
        .catch(() => null),
    ]);

    type StatusRow = { status: string; count: number; amount: string; last_at: string | null };
    const rows = stats as StatusRow[];
    const byStatus: Record<string, { count: number; amount: string; last_at: string | null }> =
      {};
    for (const row of rows) {
      byStatus[row.status] = { count: row.count, amount: row.amount, last_at: row.last_at };
    }
    const confirmed = byStatus['confirmed'];

    return {
      ...user,
      membership: memberships[0] ?? null,
      stats: {
        total_bookings: rows.reduce((sum, row) => sum + row.count, 0),
        confirmed_bookings: confirmed?.count ?? 0,
        total_spent: confirmed?.amount ?? '0',
        last_booking_at: confirmed?.last_at ?? null,
        by_status: byStatus,
      },
      loyalty_voucher_percent: voucher,
      point_transactions: pointTransactions,
    };
  }

  async update(id: string, dto: UpdateUserDto): Promise<UserResponseDto> {
    const user = await this.userRepository.findOne({ where: { id } });
    if (!user) {
      throw new NotFoundException(`User with ID ${id} not found`);
    }

    if (dto.email && dto.email.toLowerCase() !== user.email.toLowerCase()) {
      const normalizedEmail = dto.email.toLowerCase().trim();
      const existing = await this.userRepository.findOne({
        where: { email: normalizedEmail },
        withDeleted: true,
      });
      if (existing && existing.id !== id) {
        throw new ConflictException(
          `User with email ${dto.email} already exists`,
        );
      }
      user.email = normalizedEmail;
    }

    if (dto.name) user.name = dto.name.trim();
    if (dto.is_active) user.is_active = dto.is_active;
    if (dto.password) {
      user.password = await bcrypt.hash(dto.password, 10);
    }

    return await this.userRepository.save(user);
  }

  // Xóa luôn đi qua sp_delete_user (BTL2: thao tác xóa phải gọi stored procedure) để
  // áp đúng quy tắc chặn xóa (còn điểm, còn vé hiệu lực) và khóa luôn thẻ hội viên.
  async delete(id: string): Promise<void> {
    const user = await this.userRepository.findOne({ where: { id } });
    if (!user) {
      throw new NotFoundException(`User with ID ${id} not found`);
    }
    await this.deleteUserViaProcedure(id);
  }

  async findByEmail(
    email: string,
    includePassword = false,
  ): Promise<UserEntity | null> {
    const qb = this.userRepository.createQueryBuilder('user');
    qb.where('LOWER(user.email) = LOWER(:email)', { email });

    if (includePassword) {
      qb.addSelect('user.password').addSelect('user.refresh_token_hash');
    }

    return qb.getOne();
  }

  async findById(
    id: string,
    includeRefreshToken = false,
  ): Promise<UserEntity | null> {
    const qb = this.userRepository.createQueryBuilder('user');
    qb.where('user.id = :id', { id });

    if (includeRefreshToken) {
      qb.addSelect('user.refresh_token_hash');
    }

    return qb.getOne();
  }

  async updateRefreshTokenHash(
    userId: string,
    refresh_token_hash: string | null,
  ): Promise<void> {
    await this.userRepository.update({ id: userId }, { refresh_token_hash });
  }

  async updateLastLogin(userId: string): Promise<void> {
    await this.userRepository.update({ id: userId }, { last_login: new Date() });
  }

  // ===========================================================================
  // BTL2 MỤC 2.1 & 3.1: GỌI STORED PROCEDURES INSERT / UPDATE / DELETE
  // ===========================================================================

  async createUserViaProcedure(dto: any): Promise<{ message: string }> {
    try {
      await this.userRepository.query(
        `CALL sp_insert_user($1, $2, $3, $4, $5, $6, $7, $8, NULL)`,
        [
          dto.code,
          dto.name,
          dto.email,
          dto.phone,
          dto.dob || null,
          dto.province,
          // sp_insert_user lưu nguyên giá trị; băm trước để đăng nhập (bcrypt.compare) hoạt động.
          await bcrypt.hash(dto.password, 10),
          dto.role || 'customer',
        ],
      );
      return { message: 'Tạo người dùng thành công qua Stored Procedure' };
    } catch (error) {
      this.logger.error(`Lỗi sp_insert_user: ${error.message}`);
      throw new ConflictException(error.message);
    }
  }

  async updateUserViaProcedure(id: string, dto: any): Promise<{ message: string }> {
    try {
      await this.userRepository.query(
        `CALL sp_update_user($1, $2, $3, $4, $5)`,
        [
          id,
          dto.name || null,
          dto.phone || null,
          dto.province || null,
          dto.is_active ?? null,
        ],
      );
      return { message: `Cập nhật người dùng ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.logger.error(`Lỗi sp_update_user: ${error.message}`);
      throw new ConflictException(error.message);
    }
  }

  async deleteUserViaProcedure(id: string): Promise<{ message: string }> {
    try {
      await this.userRepository.query(`CALL sp_delete_user($1)`, [id]);
      return { message: `Xóa người dùng ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.logger.error(`Lỗi sp_delete_user: ${error.message}`);
      throw new ConflictException(error.message);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.3 & 3.2: GỌI STORED PROCEDURES TRUY VẤN DỮ LIỆU
  // ===========================================================================

  async getUsersWithMembershipViaProcedure(province?: string, tier?: string): Promise<any[]> {
    return await this.userRepository.manager.transaction(async (manager) => {
      await manager.query(
        `CALL sp_get_users_with_membership($1, $2, 'cur_users_mb')`,
        [province || null, tier || null],
      );
      return await manager.query(`FETCH ALL FROM "cur_users_mb"`);
    });
  }

  async getUserSpendingReportViaProcedure(tier?: string, minTotalSpent?: number): Promise<any[]> {
    return await this.userRepository.manager.transaction(async (manager) => {
      await manager.query(
        `CALL sp_report_user_spending_by_tier($1, $2, 'cur_spending_rep')`,
        [tier || null, minTotalSpent || 0],
      );
      return await manager.query(`FETCH ALL FROM "cur_spending_rep"`);
    });
  }

  // ===========================================================================
  // BTL2 MỤC 2.4 & 3.3: GỌI FUNCTIONS TÍNH TOÁN (CURSOR & LOOP)
  // ===========================================================================

  async calculateUserLoyaltyVoucherViaFunction(userId: string): Promise<{ userId: string; discountPercent: number }> {
    const result = await this.userRepository.query(
      `SELECT fn_calculate_user_loyalty_voucher($1) AS "discountPercent"`,
      [userId],
    );
    const discountPercent = result[0]?.discountPercent ?? 0;
    return { userId, discountPercent: Number(discountPercent) };
  }
}
