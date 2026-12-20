import {test} from "node:test";
import assert from "node:assert/strict";
import {validPatrolOperation,matchesPatrolReceipt,canExecutePatrol,nextPatrolStep,needsPatrolReview,patrolDateRange} from "../src/patrol-execution.mjs";
import {pointQrPayload} from "../src/patrol.mjs";
import {decodePatrolImage} from "../src/patrol-scanner.mjs";
const id=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
const base={id:id(1),userId:id(2),organizationId:id(3)};
const start={...base,kind:"start",shiftId:id(4),routeId:id(5),revisionId:id(6)};
const visit={...base,kind:"visit",runId:id(7),position:1,qr:pointQrPayload(id(8)),sample:{latitude:32.5,longitude:-117,accuracy:5}};
const finish={...base,kind:"finish",runId:id(7),complete:true};
test("patrol operations are exact, tenant-bound and type-specific",()=>{
 for(const op of [start,visit,{...visit,sample:null},finish])assert.equal(validPatrolOperation(op),true);
 for(const op of [null,{}, {...start,userId:"bad"},{...start,shiftId:null},{...start,sample:null},{...visit,position:0},{...visit,position:51},{...visit,position:1.1},{...visit,qr:id(8)},{...visit,qr:"SV-CRED:v1:"+id(8)},{...visit,sample:{latitude:0,longitude:0}},{...visit,sample:{latitude:91,longitude:0,accuracy:1}},{...visit,sample:{latitude:0,longitude:0,accuracy:1,extra:true}},{...finish,complete:"true"},{...finish,kind:"delete"}])assert.equal(validPatrolOperation(op),false,JSON.stringify(op));
 assert.equal(canExecutePatrol("guard"),true);assert.equal(canExecutePatrol("supervisor"),true);
 for(const role of ["owner","admin","monitor","auditor","hr",null])assert.equal(canExecutePatrol(role),false);
});
test("patrol receipts must match action, organization, operator, request, run and exact step",()=>{
 const s={...base,kind:"start",runId:base.id,status:"in_progress"};
 const v={...base,kind:"visit",runId:visit.runId,position:visit.position,visitId:id(9),recordedAt:"2026-12-20T23:00:00.000Z",locationStatus:"missing"};
 const f={...base,kind:"finish",runId:finish.runId,status:"completed"};
 assert.equal(matchesPatrolReceipt(start,s),true);assert.equal(matchesPatrolReceipt(visit,v),true);assert.equal(matchesPatrolReceipt(finish,f),true);
 for(const bad of [{...v,id:id(11)},{...v,organizationId:id(11)},{...v,userId:id(11)},{...v,kind:"start"},{...v,runId:id(11)},{...v,position:2},{...v,recordedAt:"yesterday"},{...v,locationStatus:"verified"},{...v,visitId:null}])assert.equal(matchesPatrolReceipt(visit,bad),false);
 assert.equal(matchesPatrolReceipt(start,{...s,runId:id(11)}),false);
 assert.equal(matchesPatrolReceipt(finish,{...f,status:"incomplete"}),false);
 assert.equal(matchesPatrolReceipt({...finish,complete:false},{...f,status:"incomplete"}),true);
});
test("progress separates registered points from GPS verification and date windows are bounded",()=>{
 const steps=[{position:1,visit_id:id(1)},{position:2,visit_id:null},{position:3,visit_id:null}];
 assert.equal(nextPatrolStep(steps),steps[1]);assert.equal(nextPatrolStep(steps.slice(0,1)),null);
 assert.equal(needsPatrolReview("inside"),false);
 for(const state of ["outside","uncertain","missing","not_configured",null])assert.equal(needsPatrolReview(state),true);
 const now=new Date("2026-12-20T23:00:00.000Z");
 assert.deepEqual(patrolDateRange({},now),{from:"2026-12-13",to:"2026-12-20",invalid:false});
 assert.equal(patrolDateRange({from:"2026-12-01",to:"2027-01-01"},now).invalid,false);
 for(const q of [{from:"2026-12-01",to:"2027-01-02"},{from:"2026-02-30",to:"2026-03-01"},{from:"2026-12-21",to:"2026-12-20"}])assert.equal(patrolDateRange(q,now).invalid,true);
});
test("scanner rejects oversized and non-image files before decoding",async()=>{
 const decoder=()=>{throw Error("Do not decode invalid input");};
 for(const file of [null,{type:"application/pdf",size:100},{type:"image/png",size:0},{type:"image/jpeg",size:10*1024*1024+1}])assert.equal(await decodePatrolImage(file,decoder),null);
});
