import {test} from "node:test";
import assert from "node:assert/strict";
import {canManageChannels,canReadChannels,normalizeChannel,validChannelCode,normalizeMessage,canPostMessage,pendingReadLabel} from "../src/communication.mjs";
import {ROLES} from "../src/access.mjs";
test("Comunicación: roles de catálogo",()=>{
 for(const r of [...ROLES,"support",null]){
  assert.equal(canManageChannels(r),["owner","admin"].includes(r));
  assert.equal(canReadChannels(r),["owner","admin","supervisor","monitor","guard"].includes(r));
 }
});
test("Códigos y categorías acotados",()=>{
 assert.deepEqual(normalizeChannel(" ops-01 ","operations"),{code:"OPS-01",kind:"operations"});
 for(const c of ["","-ABC","<script>","A B","é","A".repeat(33),"A\nB",null])assert.equal(normalizeChannel(c,"operations"),null);
 for(const k of ["external","panic","__proto__",null])assert.equal(normalizeChannel("A",k),null);
 assert.equal(validChannelCode("OPS-01"),true);assert.equal(validChannelCode("ops-01"),false);
});

test("Publicación por rol y categoría",()=>{
 for(const r of [...ROLES,"support",null]){
  for(const kind of ["operations","handover","announcements","external"]){
   assert.equal(canPostMessage(r,kind),["owner","admin"].includes(r)?["operations","handover","announcements"].includes(kind):["supervisor","monitor","guard"].includes(r)&&["operations","handover"].includes(kind));
  }
 }
});
test("Mensajes de texto acotados, sin controles, con saltos de línea",()=>{
 assert.equal(normalizeMessage(" Hola\r\n mundo \n"),"Hola\n mundo");
 assert.equal(normalizeMessage("<b>texto</b>"),"<b>texto</b>");
 assert.equal(normalizeMessage("😀".repeat(1000)),"😀".repeat(1000));
 for(const body of [null,""," \n ","A".repeat(1001),"😀".repeat(1001),"bad\u0000","bad\t","bad\r","bad\u007f"])assert.equal(normalizeMessage(body),null);
});

test("Pendientes personales limitados; no se inventa un conteo",()=>{
 assert.equal(pendingReadLabel(0),"0");assert.equal(pendingReadLabel(100),"100");assert.equal(pendingReadLabel(101),"100+");
 for(const n of [null,undefined,-1,102,1.5,"1",NaN])assert.equal(pendingReadLabel(n),null);
});
