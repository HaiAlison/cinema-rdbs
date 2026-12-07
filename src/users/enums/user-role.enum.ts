import { EUserRole } from '../../entities/user.entity';

/**
 * Account roles. `EUserRole` (the `users_role_enum` Postgres type: customer / staff / admin)
 * is the single source; `UserRole` is the name the auth layer (`@Roles`, `RolesGuard`) uses.
 */
export { EUserRole as UserRole };

/** Cinema modules, named after the frontend route segments. */
export type ModuleKey =
  | 'dashboard'
  | 'movies'
  | 'rooms'
  | 'showtimes'
  | 'combos'
  | 'bookings'
  | 'booking'
  | 'users'
  | 'reports';

/** Modules each role may open, returned by `GET /auth/me` as `permissions`. */
export const ROLE_PERMISSIONS: Record<EUserRole, ModuleKey[]> = {
  [EUserRole.ADMIN]: [
    'dashboard',
    'movies',
    'rooms',
    'showtimes',
    'combos',
    'bookings',
    'booking',
    'users',
    'reports',
  ],
  [EUserRole.STAFF]: [
    'dashboard',
    'movies',
    'rooms',
    'showtimes',
    'combos',
    'bookings',
    'booking',
  ],
  [EUserRole.CUSTOMER]: ['booking', 'bookings'],
};
