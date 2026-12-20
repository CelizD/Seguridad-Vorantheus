import { test } from "node:test";
import assert from "node:assert/strict";
import { normalizeEmail,isEmail,isUuid,isInvitationCode,isInviteRole,INVITABLE_ROLES,validSignupPassword,selectMembership } from "../src/identity.mjs";
const a="00000000-0000-4000-8000-000000000001",b="00000000-0000-4000-8000-000000000002";
const membership={id:a,role:"guard",status:"active"};
test("normaliza correo y rechaza direcciones inválidas",()=>{
 assert.equal(normalizeEmail(" USER@EXAMPLE.TEST "),"user@example.test");
 assert.equal(isEmail("user@example.test"),true);
 for(const email of ["", "user","a @example.test","user@","user@example"])assert.equal(isEmail(email),false);
});
test("no permite invitar propietarios ni roles desconocidos",()=>{
 assert.equal(INVITABLE_ROLES.length,7);
 for(const role of INVITABLE_ROLES) assert.equal(isInviteRole(role),true);
 for(const role of ["owner","staff","superadmin",""])assert.equal(isInviteRole(role),false);
});
test("códigos de invitación tienen formato esperado",()=>{
 assert.equal(isInvitationCode("ab".repeat(32)),true);
 for(const code of ["", "x".repeat(64), "a".repeat(63),"a".repeat(65),null])assert.equal(isInvitationCode(code),false);
});
test("selección de empresa valida identidad de organización y membresía activa",()=>{
 assert.equal(isUuid(a),true);
 assert.equal(selectMembership([membership],a),membership);
 assert.equal(selectMembership([membership],b),null);
 assert.equal(selectMembership([membership],"invalid"),null);
 assert.equal(selectMembership([{...membership,status:"suspended"}],a),null);
 assert.equal(selectMembership([{...membership,role:"invalid"}],a),null);
 assert.equal(selectMembership([],a),null);
});
test("longitud de contraseña de registro",()=>{
 assert.equal(validSignupPassword("a".repeat(12)),true);
 for(const value of ["short","a".repeat(129),null])assert.equal(validSignupPassword(value),false);
});
