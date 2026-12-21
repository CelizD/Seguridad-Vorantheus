import assert from "node:assert/strict";
import { test } from "node:test";
import { ROLES, OPTIONAL_MODULES, canManageStructure, canManageRoles, canReadSite, isOptionalModule } from "../src/access.mjs";
const member = (role, status = "active") => ({organizationId: "org-a", role, status});
const site = {id: "site-a", organizationId: "org-a"};
test("catálogo de roles fijos sin duplicados", () => {
  assert.equal(new Set(ROLES).size, 8);
});
test("solo dueño y administrador gestionan estructura", () => {
  for (const role of ROLES) assert.equal(canManageStructure(member(role)), ["owner","admin"].includes(role));
  assert.equal(canManageStructure(member("admin","suspended")), false);
  assert.equal(canManageStructure(null), false);
});
test("solo dueño activo cambia roles", () => {
  for (const role of ROLES) assert.equal(canManageRoles(member(role)), role === "owner");
  assert.equal(canManageRoles(member("owner","suspended")), false);
});
test("ni el propietario puede acceder a instalaciones de otro tenant", () => {
  for (const role of ROLES) assert.equal(canReadSite(member(role), {...site,organizationId:"org-b"}, [site.id]), false);
});
test("roles globales y operativos por asignación", () => {
  for (const role of ["owner","admin","operations","auditor"]) assert.equal(canReadSite(member(role),site), true);
  for (const role of ["supervisor","monitor","guard"]) {
    assert.equal(canReadSite(member(role),site), false);
    assert.equal(canReadSite(member(role),site,[site.id]), true);
  }
  assert.equal(canReadSite(member("hr"),site,[site.id]), false);
  assert.equal(canReadSite(member("guard","suspended"),site,[site.id]), false);
  assert.equal(canReadSite(member("unknown"),site,[site.id]), false);
});
test("solo módulos opcionales son configurables", () => {
  assert.deepEqual(OPTIONAL_MODULES, ["visitors","monitoring","client_portal","equipment","supervision","forms","preregistration","vehicles","panic_drills","communication","automation","integrations","indicators","asset_goods","parcels","emergencies","prepayroll","commercial"]);
  for (const key of OPTIONAL_MODULES) assert.equal(isOptionalModule(key),true);
  for (const key of ["iam","rounds","organization","panic","unknown"]) assert.equal(isOptionalModule(key),false);
});
