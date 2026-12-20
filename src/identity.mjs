import { ROLES } from "./access.mjs";
export const INVITABLE_ROLES = Object.freeze(ROLES.filter(role => role !== "owner"));
export const normalizeEmail = value => typeof value === "string" ? value.trim().toLowerCase() : "";
export const isEmail = value => typeof value === "string" && value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
export const isUuid = value => typeof value === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
export const isInvitationCode = value => typeof value === "string" && /^[a-f0-9]{64}$/.test(value);
export const isInviteRole = value => INVITABLE_ROLES.includes(value);
export const validSignupPassword = value => typeof value === "string" && value.length >= 12 && value.length <= 128;
// A stale or forged selector never grants access, even if the value is a valid UUID.
export function selectMembership(memberships, selectedId) {
  if (!isUuid(selectedId)) return null;
  return memberships.find(m => m.id === selectedId && m.status === "active" && ROLES.includes(m.role)) ?? null;
}
