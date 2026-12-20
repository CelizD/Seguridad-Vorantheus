export const ROLES: readonly string[];
export const OPTIONAL_MODULES: readonly string[];
export function canManageStructure(membership:unknown): boolean;
export function canManageRoles(membership:unknown): boolean;
export function canReadSite(membership:unknown,site:unknown,assignedSiteIds?:readonly string[]): boolean;
export function isOptionalModule(key:unknown): key is string;
