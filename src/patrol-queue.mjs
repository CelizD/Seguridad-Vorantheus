import {makeScope,validIsoTime} from "./guard-queue.mjs";
import {validPatrolOperation,matchesPatrolReceipt} from "./patrol-execution.mjs";
import {isUuid} from "./identity.mjs";
import {MAX_MASKS,MAX_EVIDENCE_INPUT,sha256Pattern,validReportMeta} from "./patrol-evidence.mjs";
export const MAX_PATROL_PENDING=104,MAX_LOCAL_JPEG=300000;
const uuid=v=>isUuid(v)&&v===v.toLowerCase();
const exact=(v,keys)=>v&&typeof v==="object"&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
export function validPatrolItem(v){
 if(!v||!uuid(v.id)||!uuid(v.userId)||!uuid(v.organizationId)||!uuid(v.runId)||!validIsoTime(v.capturedAt))return false;
 const common=["id","userId","organizationId","runId","capturedAt","type"];
 if(v.type==="operation")return exact(v,[...common,"operation","offline"])&&typeof v.offline==="boolean"&&validPatrolOperation(v.operation)&&v.operation.id===v.id&&v.operation.userId===v.userId&&v.operation.organizationId===v.organizationId&&(v.operation.kind==="start"?v.runId===v.id&&!v.offline:v.operation.runId===v.runId);
 if(v.type==="photo")return exact(v,[...common,"position","redactions","blob"])&&Number.isInteger(v.position)&&v.position>=1&&v.position<=50&&Number.isInteger(v.redactions)&&v.redactions>=0&&v.redactions<=MAX_MASKS&&v.blob instanceof Blob&&v.blob.type==="image/jpeg"&&v.blob.size>=100&&v.blob.size<=MAX_LOCAL_JPEG&&v.blob.size<=MAX_EVIDENCE_INPUT;
 return v.type==="report"&&exact(v,common);
}
export function operationItem(operation,offline=false,capturedAt=new Date().toISOString()){
 return {type:"operation",id:operation.id,userId:operation.userId,organizationId:operation.organizationId,runId:operation.kind==="start"?operation.id:operation.runId,capturedAt,operation,offline};
}
export function photoItem(scope,runId,position,redactions,blob,id=crypto.randomUUID(),capturedAt=new Date().toISOString()){
 return {type:"photo",id,userId:scope.userId,organizationId:scope.organizationId,runId,position,redactions,blob,capturedAt};
}
function reportItem(item){return {type:"report",id:item.id,userId:item.userId,organizationId:item.organizationId,runId:item.runId,capturedAt:item.capturedAt};}
function slot(v){return v.type==="report"?"report":v.type==="photo"?"photo:"+v.position:v.operation.kind==="visit"?"visit:"+v.operation.position:v.operation.kind;}
export function matchesItemReceipt(v,r){
 if(!validPatrolItem(v)||!r)return false;
 if(v.type==="operation")return matchesPatrolReceipt(v.operation,r)&&(v.operation.kind!=="visit"||r.capturedAt===v.capturedAt&&["live","deferred"].includes(r.captureSource)&&(!v.offline||r.captureSource==="deferred")&&(r.captureSource!=="deferred"||r.locationStatus!=="inside"));
 if(v.type==="photo")return r.run_id===v.runId&&r.position===v.position&&r.request_id===v.id&&sha256Pattern.test(r.sha256??"")&&r.userId===v.userId&&r.organizationId===v.organizationId;
 return validReportMeta(r,v.runId)&&r.userId===v.userId&&r.organizationId===v.organizationId;
}
function req(r){return new Promise((resolve,reject)=>{r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error??Error("IndexedDB request failed"));});}
function done(tx){return new Promise((resolve,reject)=>{tx.oncomplete=resolve;tx.onabort=()=>reject(tx.error??Error("Transaction aborted"));tx.onerror=()=>reject(tx.error??Error("Transaction failed"));});}
export function createPatrolQueue(indexedDB,dbName="sv-patrol-queue-v1"){
 if(!indexedDB)throw Error("IndexedDB unavailable");
 async function transact(mode,fn){
  const open=indexedDB.open(dbName,1);open.onupgradeneeded=()=>{const s=open.result.createObjectStore("pending",{keyPath:"sequence",autoIncrement:true});s.createIndex("scope","scope");s.createIndex("slot","slot",{unique:true});};
  const db=await req(open);db.onversionchange=()=>db.close();
  try{const tx=db.transaction("pending",mode),end=done(tx);end.catch(()=>{});try{const result=await fn(tx.objectStore("pending"));await end;return result;}catch(e){try{tx.abort();}catch{}await end.catch(()=>{});throw e;}}finally{db.close();}
 }
 const normalized=s=>makeScope(s.userId,s.organizationId);
 const key=(s,v)=>s.key+":"+v.runId+":"+slot(v);
 function scoped(s,v){return validPatrolItem(v)&&v.userId===s.userId&&v.organizationId===s.organizationId;}
 return {
  async list(scope){const s=normalized(scope);return transact("readonly",async store=>(await req(store.index("scope").getAll(s.key))).sort((a,b)=>a.sequence-b.sequence));},
  async enqueue(scope,item){
   const s=normalized(scope);if(!scoped(s,item)||item.type==="report")throw Error("Invalid queue item");
   return transact("readwrite",async store=>{
    const records=await req(store.index("scope").getAll(s.key));
    const existing=records.find(r=>r.slot===key(s,item));if(existing)return existing;
    // One pending run per scope. Avoid mixing actions from a stale tab with another run.
    if(records.some(r=>r.item.runId!==item.runId))throw Error("Resolve pending patrol first");
    if(records.some(r=>r.item.type==="report"||(r.item.type==="operation"&&r.item.operation.kind==="finish")))throw Error("Patrol already queued for closing");
    const finish=item.type==="operation"&&item.operation.kind==="finish";
    if(records.length+(finish?2:1)>MAX_PATROL_PENDING)throw Error("Queue full");
    const add=async v=>{const row={scope:s.key,slot:key(s,v),item:v};return {...row,sequence:await req(store.add(row))};};
    const row=await add(item);if(finish)await add(reportItem(item));return row;
   });
  },
  async discard(scope,runId,expectedSequences){
   const s=normalized(scope);if(!uuid(runId)||!Array.isArray(expectedSequences)||!expectedSequences.length)throw Error("Invalid discard request");
   return transact("readwrite",async store=>{
    const rows=(await req(store.index("scope").getAll(s.key))).sort((a,b)=>a.sequence-b.sequence);
    if(rows.length!==expectedSequences.length||rows.some((r,i)=>r.sequence!==expectedSequences[i]||r.item.runId!==runId))throw Error("Queue changed");
    for(const row of rows)await req(store.delete(row.sequence));
    return rows.length;
   });
  },
  async acknowledge(scope,row,receipt){
   const s=normalized(scope);if(!scoped(s,row.item)||!matchesItemReceipt(row.item,receipt))throw Error("Receipt mismatch");
   return transact("readwrite",async store=>{const current=await req(store.get(row.sequence));if(!current||current.scope!==s.key||current.slot!==key(s,row.item)||current.item.id!==row.item.id)return false;await req(store.delete(row.sequence));return true;});
  }
 };
}
export async function syncPatrolQueue(queue,scope,send,shouldContinue=()=>true,onReceipt=()=>{}){
 let acknowledged=0;
 for(const row of await queue.list(scope)){
  if(!shouldContinue())return {acknowledged,reason:"locked"};
  try{
   const result=await send(row.item);
   if(!shouldContinue())return {acknowledged,reason:"locked"};
   if(!result?.ok)return {acknowledged,reason:result?.reason??"network"};
   if(!matchesItemReceipt(row.item,result.receipt))return {acknowledged,reason:"receipt"};
   if(await queue.acknowledge(scope,row,result.receipt))acknowledged++;
   onReceipt(row.item,result.receipt);
  }catch{return {acknowledged,reason:"network"};}
 }
 return {acknowledged,reason:null};
}
// Pending actions advance the local form, never the official progress counters.
export function projectPatrol(steps,positions,rows,runId){
 const visits=new Set(steps.filter(s=>s.visit_id!==null).map(s=>s.position)),photos=new Set(positions);let closing=false;
 for(const {item:v} of rows){if(v.runId!==runId)continue;if(v.type==="photo")photos.add(v.position);else if(v.type==="operation"){if(v.operation.kind==="visit")visits.add(v.operation.position);if(v.operation.kind==="finish")closing=true;}else closing=true;}
 return {next:steps.find(s=>!visits.has(s.position))??null,missing:steps.find(s=>visits.has(s.position)&&!photos.has(s.position))??null,closing};
}
