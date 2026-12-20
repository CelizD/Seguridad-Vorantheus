import {test} from "node:test";
import assert from "node:assert/strict";
import {IDBFactory} from "fake-indexeddb";
import {makeScope} from "../src/guard-queue.mjs";
import {createPatrolQueue,operationItem,photoItem,validPatrolItem,matchesItemReceipt,syncPatrolQueue,projectPatrol,MAX_LOCAL_JPEG} from "../src/patrol-queue.mjs";
import sharp from "sharp";
const id=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0"),scope=makeScope(id(1),id(2)),other=makeScope(id(1),id(3)),runId=id(4),capturedAt="2026-12-20T23:20:00.000Z";
const op=(n,kind,more)=>operationItem({id:id(n),userId:scope.userId,organizationId:scope.organizationId,kind,runId,...more},true,capturedAt);
const visit=(position,n=10+position)=>op(n,"visit",{position,qr:"SV-POINT:v1:"+id(99+position),sample:{latitude:32.5,longitude:-117,accuracy:10}});
const jpg=async()=>new Blob([await sharp({create:{width:100,height:100,channels:3,background:"#000"}}).jpeg().toBuffer()],{type:"image/jpeg"});
const receipt=item=>{
 if(item.type==="photo")return {run_id:item.runId,position:item.position,request_id:item.id,sha256:"a".repeat(64),userId:item.userId,organizationId:item.organizationId};
 if(item.type==="report")return {run_id:item.runId,sha256:"b".repeat(64),size_bytes:100,image_count:2,generated_at:capturedAt,userId:item.userId,organizationId:item.organizationId};
 return {...item.operation,runId:item.runId,...(item.operation.kind==="visit"?{visitId:id(99),recordedAt:capturedAt,capturedAt:item.capturedAt,captureSource:"deferred",locationStatus:"uncertain"}:{status:item.operation.kind==="start"?"in_progress":item.operation.complete?"completed":"incomplete"})};
};
test("offline visit, flattened photo and finish persist and replay FIFO with atomic PDF job",async()=>{
 const factory=new IDBFactory(),q=createPatrolQueue(factory),blob=await jpg(),awaitBlob=await blob.arrayBuffer();
 const first=await q.enqueue(scope,visit(1)),dupe=await q.enqueue(scope,visit(1,88));assert.equal(dupe.item.id,first.item.id);
 await q.enqueue(scope,photoItem(scope,runId,1,1,blob,id(21),capturedAt));
 await q.enqueue(scope,visit(2));await q.enqueue(scope,photoItem(scope,runId,2,0,blob,id(22),capturedAt));
 await q.enqueue(scope,op(30,"finish",{complete:true}));
 await assert.rejects(q.enqueue(scope,visit(3)),/closing/);
 const recovered=createPatrolQueue(factory),rows=await recovered.list(scope);
 assert.equal(rows.length,6);assert.deepEqual(rows.map(r=>r.item.type==="operation"?r.item.operation.kind:r.item.type),["visit","photo","visit","photo","finish","report"]);
 assert.equal(await rows[1].item.blob.arrayBuffer().then(b=>Buffer.from(b).equals(Buffer.from(awaitBlob))),true);
 assert.deepEqual(projectPatrol([{position:1,visit_id:null},{position:2,visit_id:null}],[],rows,runId),{next:null,missing:null,closing:true});
 const sent=[];const paused=await syncPatrolQueue(recovered,scope,async item=>{sent.push(item.type);return item.type==="photo"?{ok:false,reason:"network"}:{ok:true,receipt:receipt(item)};});
 assert.deepEqual(paused,{acknowledged:1,reason:"network"});assert.equal((await recovered.list(scope)).length,5);
 const complete=await syncPatrolQueue(recovered,scope,async item=>({ok:true,receipt:receipt(item)}));assert.deepEqual(complete,{acknowledged:5,reason:null});assert.equal((await recovered.list(scope)).length,0);
});
test("queue is scoped and conflicting run or receipt never clears pending evidence",async()=>{
 const q=createPatrolQueue(new IDBFactory()),row=await q.enqueue(scope,visit(1));
 const otherOp=operationItem({...visit(2).operation,organizationId:other.organizationId},true,capturedAt);await q.enqueue(other,otherOp);
 await assert.rejects(q.enqueue(scope,operationItem({...visit(2).operation,runId:id(5)},true,capturedAt)),/pending patrol/);
 assert.equal((await q.list(other)).length,1);
 const invalid=await syncPatrolQueue(q,scope,async item=>({ok:true,receipt:{...receipt(item),captureSource:"live",locationStatus:"inside"}}));
 assert.equal(invalid.reason,"receipt");assert.equal((await q.list(scope)).length,1);
 const conflict=await syncPatrolQueue(q,scope,async()=>({ok:false,reason:"stale"}));assert.equal(conflict.reason,"stale");assert.equal((await q.list(scope)).length,1);
 await assert.rejects(q.acknowledge(other,row,receipt(row.item)),/mismatch/);
 await assert.rejects(q.discard(scope,runId,[row.sequence+1]),/changed/);
 assert.equal(await q.discard(scope,runId,[row.sequence]),1);assert.equal((await q.list(other)).length,1);
});
test("local projection never treats pending visits as official and requires photo before next capture",async()=>{
 const q=createPatrolQueue(new IDBFactory()),steps=[{position:1,visit_id:null},{position:2,visit_id:null}],v=visit(1);
 await q.enqueue(scope,v);
 assert.deepEqual(projectPatrol(steps,[],await q.list(scope),runId),{next:steps[1],missing:steps[0],closing:false});
 await q.enqueue(scope,photoItem(scope,runId,1,0,await jpg(),id(22),capturedAt));
 assert.deepEqual(projectPatrol(steps,[],await q.list(scope),runId),{next:steps[1],missing:null,closing:false});
 assert.equal(steps[0].visit_id,null);
 assert.equal(validPatrolItem(photoItem(scope,runId,1,0,new Blob([new Uint8Array(MAX_LOCAL_JPEG+1)],{type:"image/jpeg"}))),false);
 assert.equal(validPatrolItem(photoItem(scope,runId,1,0,new Blob([new Uint8Array(120)],{type:"image/png"}))),false);
 assert.equal(matchesItemReceipt(v,{...receipt(v),capturedAt:"2026-12-20T23:21:00.000Z"}),false);
});
test("scope change during send does not acknowledge pending operation",async()=>{
 const q=createPatrolQueue(new IDBFactory());await q.enqueue(scope,visit(1));let active=true;
 const result=await syncPatrolQueue(q,scope,async item=>{active=false;return {ok:true,receipt:receipt(item)};},()=>active);
 assert.equal(result.reason,"locked");assert.equal((await q.list(scope)).length,1);
});
