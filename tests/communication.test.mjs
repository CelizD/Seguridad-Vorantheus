import {test} from "node:test";
import assert from "node:assert/strict";
import {canManageChannels,canReadChannels,normalizeChannel,validChannelCode} from "../src/communication.mjs";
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
