// Catálogo compartido del núcleo; nunca usarlo como sustituto de RLS.
export const ROLES = Object.freeze([
  "owner", "admin", "operations", "auditor", "supervisor", "monitor", "guard", "hr"
]);
export const OPTIONAL_MODULES = Object.freeze(["visitors", "monitoring", "client_portal", "equipment", "supervision", "forms", "preregistration", "vehicles", "panic_drills", "communication", "automation", "integrations", "indicators", "asset_goods", "parcels", "emergencies", "prepayroll","commercial"]);
const broad = new Set(["owner", "admin", "operations", "auditor"]);
const scoped = new Set(["supervisor", "monitor", "guard"]);
export function canManageStructure(membership) {
  return membership?.status === "active" && ["owner", "admin"].includes(membership.role);
}
export function canManageRoles(membership) {
  return membership?.status === "active" && membership.role === "owner";
}
export function canReadSite(membership, site, assignedSiteIds = []) {
  if (!membership || !site || membership.status !== "active" ||
      membership.organizationId !== site.organizationId) return false;
  return broad.has(membership.role) ||
    (scoped.has(membership.role) && assignedSiteIds.includes(site.id));
}
export function isOptionalModule(moduleKey) {
  return OPTIONAL_MODULES.includes(moduleKey);
}
