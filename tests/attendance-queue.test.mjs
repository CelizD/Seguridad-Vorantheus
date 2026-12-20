import {test} from "node:test";
import assert from "node:assert/strict";
import {IDBFactory} from "fake-indexeddb";
import {makeScope} from "../src/guard-queue.mjs";
import {createAttendanceQueue,validAttendancePayload,validAttendanceRequest,toAttendancePayload,matchesAttendanceReceipt,syncAttendanceQueue,MAX_ATTENDANCE_PENDING} from "../src/attendance-queue.mjs";
const uuid=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
const scope=makeScope(uuid(1),uuid(2)),other=makeScope(uuid(1),uuid(3)),otherUser=makeScope(uuid(4),uuid(2)),shift=uuid(5);
const t="2026-12-20T23:00:00.000Z",earlier="2026-12-20T22:00:00.000Z";
const makeReceipt=(p,status="pending_review",reason="offline")=>({...p,status,reason,eventId:status==="confirmed"?uuid(100):null,receivedAt:t});
test("operation contract rejects altered identifiers, extra data, offline GPS and wrong receipts",()=>{
 const p={id:uuid(10),userId:scope.userId,organizationId:scope.organizationId,shiftId:shift,kind:"in",capturedAt:t};
 assert.equal(validAttendancePayload(p),true);assert.equal(validAttendancePayload({...p,gps:{}}),false);assert.equal(validAttendancePayload({...p,kind:"entry"}),false);
 assert.equal(validAttendanceRequest({operation:p,live:false,sample:null}),true);
 assert.equal(validAttendanceRequest({operation:p,live:false,sample:{latitude:0,longitude:0,accuracy:1}}),false);
 assert.equal(validAttendanceRequest({operation:p,live:true,sample:{latitude:0,longitude:0,accuracy:1}}),true);
 assert.equal(matchesAttendanceReceipt(p,makeReceipt(p)),true);
 for(const change of [{organizationId:other.organizationId},{userId:otherUser.userId},{shiftId:uuid(6)},{kind:"out"},{capturedAt:earlier},{id:uuid(11)},{eventId:uuid(100)},{reason:"unknown"},{receivedAt:"bad"}])assert.equal(Boolean(matchesAttendanceReceipt(p,{...makeReceipt(p),...change})),false);
 assert.equal(matchesAttendanceReceipt(p,makeReceipt(p,"confirmed","live")),true);
});
test("persistent queue deduplicates same mark across tabs and preserves insertion order despite clock rollback",async()=>{
 const idb=new IDBFactory(),a=createAttendanceQueue(idb),b=createAttendanceQueue(idb);
 const r=await a.enqueue(scope,{shiftId:shift,kind:"in",id:uuid(11),capturedAt:t});
 const replay=await b.enqueue(scope,{shiftId:shift,kind:"in",id:uuid(12),capturedAt:earlier});
 assert.equal(replay.id,r.id);assert.equal(replay.capturedAt,t);
 await b.enqueue(scope,{shiftId:shift,kind:"out",id:uuid(13),capturedAt:earlier});
 await a.enqueue(other,{shiftId:shift,kind:"in",id:uuid(14),capturedAt:t});
 await a.enqueue(otherUser,{shiftId:shift,kind:"in",id:uuid(15),capturedAt:t});
 const rows=await createAttendanceQueue(idb).list(scope);assert.deepEqual(rows.map(x=>x.kind),["in","out"]);
 assert.equal((await a.list(other)).length,1);assert.equal((await a.list(otherUser)).length,1);
 assert.deepEqual(Object.keys(toAttendancePayload(rows[0])).sort(),["capturedAt","id","kind","organizationId","shiftId","userId"]);
});
test("failed send keeps queue; exact durable conflict and review receipts remove only their own operations",async()=>{
 const q=createAttendanceQueue(new IDBFactory());
 await q.enqueue(scope,{shiftId:shift,kind:"in",id:uuid(11),capturedAt:t});await q.enqueue(scope,{shiftId:shift,kind:"out",id:uuid(12),capturedAt:t});
 await q.enqueue(other,{shiftId:shift,kind:"in",id:uuid(13),capturedAt:t});
 assert.deepEqual(await syncAttendanceQueue(q,scope,async()=>{throw Error("lost");}),{acknowledged:0,reason:"network"});
 assert.equal((await q.list(scope)).length,2);
 assert.deepEqual(await syncAttendanceQueue(q,scope,async p=>({ok:true,receipt:{...makeReceipt(p),shiftId:uuid(6)}})),{acknowledged:0,reason:"receipt"});
 let receipts=[];const result=await syncAttendanceQueue(q,scope,async p=>({ok:true,receipt:makeReceipt(p,p.kind==="in"?"conflict":"pending_review",p.kind==="in"?"window":"offline")}),()=>true,r=>receipts.push(r.status));
 assert.deepEqual(result,{acknowledged:2,reason:null});assert.deepEqual(receipts,["conflict","pending_review"]);assert.equal((await q.list(scope)).length,0);assert.equal((await q.list(other)).length,1);
});
test("scope lock stops replay and stale receipts cannot acknowledge replacement rows",async()=>{
 const q=createAttendanceQueue(new IDBFactory());let r=await q.enqueue(scope,{shiftId:shift,kind:"in",id:uuid(11),capturedAt:t});
 const p=toAttendancePayload(r);
 assert.deepEqual(await syncAttendanceQueue(q,scope,async()=>{throw Error("should not send");},()=>false),{acknowledged:0,reason:"locked"});
 await assert.rejects(q.acknowledge(other,p,makeReceipt(p)));
 assert.equal(await q.acknowledge(scope,p,makeReceipt(p)),true);
 r=await q.enqueue(scope,{shiftId:shift,kind:"in",id:uuid(12),capturedAt:t});
 assert.equal(await q.acknowledge(scope,p,makeReceipt(p)),false);assert.equal((await q.list(scope))[0].id,r.id);
});
test("capacity per scope is bounded and never discards old entries",async()=>{
 const q=createAttendanceQueue(new IDBFactory());
 for(let i=0;i<MAX_ATTENDANCE_PENDING;i++)await q.enqueue(scope,{shiftId:uuid(1000+i),kind:"in",id:uuid(2000+i),capturedAt:t});
 await assert.rejects(q.enqueue(scope,{shiftId:uuid(9999),kind:"in",id:uuid(9998),capturedAt:t}),/full/);
 assert.equal((await q.list(scope)).length,MAX_ATTENDANCE_PENDING);assert.equal((await q.list(scope))[0].id,uuid(2000));
 await q.enqueue(other,{shiftId:shift,kind:"in",id:uuid(80),capturedAt:t});assert.equal((await q.list(other)).length,1);
});
