import {test} from "node:test";
import assert from "node:assert/strict";
import {IDBFactory} from "fake-indexeddb";
import {createGuardQueue,makeScope,validCheckPayload,canUseGuardWorkspace,matchesReceipt,syncGuardQueue,MAX_PENDING,toPayload} from "../src/guard-queue.mjs";
const a="00000000-0000-4000-8000-000000000001",b="00000000-0000-4000-8000-000000000002",c="00000000-0000-4000-8000-000000000003";
const time="2026-12-20T22:00:00.000Z",scope=makeScope(a,b),otherTenant=makeScope(a,c),otherUser=makeScope(c,b);
const receipt=payload=>({id:payload.id,userId:payload.userId,organizationId:payload.organizationId,receivedAt:time});
const db=()=>createGuardQueue(new IDBFactory());
const id=n=>"10000000-0000-4000-8000-"+String(n).padStart(12,"0");
test("PWA autorizada solo para guardia y supervisor",()=>{
 for(const role of ["guard","supervisor"])assert.equal(canUseGuardWorkspace(role),true);
 for(const role of ["owner","admin","support","monitor",null])assert.equal(canUseGuardWorkspace(role),false);
 assert.throws(()=>makeScope("invalid",b));
});
test("validación estricta de comprobación sin datos adicionales",()=>{
 const payload={id:id(1),userId:a,organizationId:b,kind:"connectivity_check",capturedAt:time};
 assert.equal(validCheckPayload(payload),true);
 for(const wrong of [{...payload,photo:"private"},{...payload,kind:"attendance"},{...payload,capturedAt:"not-a-date"},{...payload,userId:"invalid"},{...payload,id:""}])assert.equal(validCheckPayload(wrong),false);
});
test("IndexedDB persiste al crear nueva instancia y aísla por cuenta y empresa",async()=>{
 const factory=new IDBFactory(),q=createGuardQueue(factory);
 const check=await q.enqueue(scope,{id:id(1),capturedAt:time});
 await q.enqueue(otherTenant,{id:id(1),capturedAt:time});
 await q.enqueue(otherUser,{id:id(1),capturedAt:time});
 const reopened=createGuardQueue(factory);
 assert.deepEqual(await reopened.list(scope),[check]);
 assert.equal((await reopened.list(otherTenant)).length,1);assert.equal((await reopened.list(otherUser)).length,1);
 await assert.rejects(reopened.enqueue(scope,{id:id(1),capturedAt:time}));
 assert.equal((await reopened.list(scope)).length,1);
});
test("la cola se conserva al fallar red y luego confirma solo con recibo exacto",async()=>{
 const q=db(),one=await q.enqueue(scope,{id:id(1),capturedAt:time});
 await q.enqueue(scope,{id:id(2),capturedAt:time});
 assert.deepEqual(await syncGuardQueue(q,scope,async()=>{throw new Error("offline");}),{confirmed:0,reason:"network"});
 assert.equal((await q.list(scope)).length,2);
 const bad=await syncGuardQueue(q,scope,async payload=>({ok:true,receipt:{...receipt(payload),organizationId:c}}));
 assert.deepEqual(bad,{confirmed:0,reason:"receipt"});
 assert.equal((await q.list(scope)).length,2);
 assert.equal(matchesReceipt(scope,one.id,receipt(one)),true);
 const ok=await syncGuardQueue(q,scope,async payload=>({ok:true,receipt:receipt(payload)}));
 assert.deepEqual(ok,{confirmed:2,reason:null});assert.equal((await q.list(scope)).length,0);
});
test("falla parcial, cambio de sesión y acuse repetido no pierden pendientes",async()=>{
 const q=db();await q.enqueue(scope,{id:id(1),capturedAt:time});const two=await q.enqueue(scope,{id:id(2),capturedAt:time});
 await q.enqueue(otherUser,{id:id(2),capturedAt:time});
 const partial=await syncGuardQueue(q,scope,async payload=>payload.id===id(1)?({ok:true,receipt:receipt(payload)}):({ok:false,reason:"scope"}));
 assert.deepEqual(partial,{confirmed:1,reason:"scope"});assert.deepEqual(await q.list(scope),[two]);assert.equal((await q.list(otherUser)).length,1);
 assert.equal((await syncGuardQueue(q,scope,async()=>{assert.fail("locked");},()=>false)).reason,"locked");
 await assert.rejects(q.acknowledge(scope,two.id,{...receipt(two),userId:c}));
 assert.equal(await q.acknowledge(scope,two.id,receipt(two)),true);
 assert.equal(await q.acknowledge(scope,two.id,receipt(two)),false);
 assert.equal((await q.list(otherUser)).length,1);
});
test("límite de cola evita descarte de datos al llenarse",async()=>{
 const q=db();
 for(let n=1;n<=MAX_PENDING;n++)await q.enqueue(scope,{id:id(n),capturedAt:time});
 await assert.rejects(q.enqueue(scope,{id:id(MAX_PENDING+1),capturedAt:time}),/Queue limit/);
 assert.equal((await q.list(scope)).length,MAX_PENDING);
 assert.deepEqual(Object.keys(toPayload((await q.list(scope))[0])).sort(),["capturedAt","id","kind","organizationId","userId"]);
});
