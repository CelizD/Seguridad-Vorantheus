import {test} from "node:test";
import assert from "node:assert/strict";
import {STAFF_ROLES,canManageCompanies,canManageStaff,isStaffRole,canAdministerCompany,canAuditCompany,isPlan,isStatus,isEntityName,isAssignableRole} from "../src/administration.mjs";
test("Staff distingue soporte de administración y superadministrador",()=>{
 for(const role of STAFF_ROLES){assert.equal(isStaffRole(role),true);assert.equal(canManageCompanies(role),role!=="support");assert.equal(canManageStaff(role),role==="superadmin");}
 for(const role of ["owner","admin","guard","auditor","",null]){assert.equal(isStaffRole(role),false);assert.equal(canManageCompanies(role),false);assert.equal(canManageStaff(role),false);}
});
test("Los permisos empresariales nunca se derivan del rol de Staff",()=>{
 for(const role of ["owner","admin"])assert.equal(canAdministerCompany(role),true);
 assert.equal(canAuditCompany("auditor"),true);
 assert.equal(canAdministerCompany("auditor"),false);
 for(const role of [...STAFF_ROLES,"guard","supervisor","monitor","hr","operations",null]){
   assert.equal(canAdministerCompany(role),false);assert.equal(canAuditCompany(role),false);
 }
});
test("Los planes y estados están limitados",()=>{
 for(const plan of ["pilot","standard"])assert.equal(isPlan(plan),true);
 for(const plan of ["",null,"free","enterprise"])assert.equal(isPlan(plan),false);
 assert.equal(isStatus("active"),true);assert.equal(isStatus("suspended"),true);assert.equal(isStatus("deleted"),false);
});
test("Valida nombres de entidades y asignaciones por rol",()=>{
 assert.equal(isEntityName("  Empresa  "),true);
 for(const name of ["","   ","x".repeat(161),null])assert.equal(isEntityName(name),false);
 for(const role of ["guard","monitor","supervisor"])assert.equal(isAssignableRole(role),true);
 for(const role of ["owner","admin","auditor","support","hr"])assert.equal(isAssignableRole(role),false);
});
