// Presentation helpers; database RLS and RPCs remain the authorization boundary.
export const STAFF_ROLES = Object.freeze(["superadmin","platform_admin","support"]);
export const ACCOUNT_STATUSES = Object.freeze(["active","suspended"]);
export const PLAN_CODES = Object.freeze(["pilot","standard"]);
export const isStaffRole = role => STAFF_ROLES.includes(role);
export const canManageCompanies = role => role === "superadmin" || role === "platform_admin";
export const canManageStaff = role => role === "superadmin";
export const canAdministerCompany = role => role === "owner" || role === "admin";
export const canAuditCompany = role => canAdministerCompany(role) || role === "auditor";
export const isStatus = value => ACCOUNT_STATUSES.includes(value);
export const isPlan = value => PLAN_CODES.includes(value);
export const isEntityName = value => typeof value === "string" && value.trim().length >= 1 && value.trim().length <= 160;
export const isAssignableRole = role => ["supervisor","monitor","guard"].includes(role);
