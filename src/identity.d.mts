export const INVITABLE_ROLES: readonly string[];
export function normalizeEmail(value: unknown): string;
export function isEmail(value: unknown): value is string;
export function isUuid(value: unknown): value is string;
export function isInvitationCode(value: unknown): value is string;
export function isInviteRole(value: unknown): value is string;
export function validSignupPassword(value: unknown): value is string;
export function selectMembership<T extends {id: string; role: string; status: string}>(memberships: readonly T[], selectedId: unknown): T | null;
