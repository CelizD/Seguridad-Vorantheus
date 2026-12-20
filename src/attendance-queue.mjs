import {isUuid} from "./identity.mjs";
import {makeScope,validIsoTime} from "./guard-queue.mjs";
import {validGpsSample} from "./attendance.mjs";
export const MAX_ATTENDANCE_PENDING=250;
export const SYNC_STATUSES=Object.freeze(["confirmed","pending_review","conflict","rejected"]);
export const SYNC_REASONS=Object.freeze(["live","delayed","offline","reviewed","declined","already_marked","already_pending","cancelled","clock","window","assignment","conditions","entry_required","later_attendance","inactive"]);
export const SYNC_LABELS=Object.freeze({confirmed:"Confirmada",pending_review:"Recibida · pendiente de revisión",conflict:"Conflicto · revisar",rejected:"Rechazada"});
export const SYNC_REASON_LABELS=Object.freeze({live:"Marca en línea",delayed:"Entrega retrasada",offline:"Captura sin conexión",reviewed:"Aprobada por administración",declined:"Rechazada por administración",already_marked:"Ya existe una marca oficial",already_pending:"Ya existe evidencia pendiente de esa marca",cancelled:"Turno cancelado",clock:"Hora futura o fuera del plazo de 7 días",window:"Hora fuera de ventana o secuencia",assignment:"Asignación no vigente",conditions:"No cumple condiciones de asistencia",entry_required:"Primero resolver la entrada",later_attendance:"Hay otra asistencia incompatible",inactive:"Personal inactivo"});
const uuid=v=>isUuid(v)&&v===v.toLowerCase();
const kind=v=>v==="in"||v==="out";
function exactKeys(value,keys){return Boolean(value&&typeof value==="object"&&!Array.isArray(value)&&Object.keys(value).length===keys.length&&keys.every(k=>Object.hasOwn(value,k)));}
export function validAttendancePayload(v){
 return exactKeys(v,["id","userId","organizationId","shiftId","kind","capturedAt"])&&uuid(v.id)&&uuid(v.userId)&&uuid(v.organizationId)&&uuid(v.shiftId)&&kind(v.kind)&&validIsoTime(v.capturedAt);
}
export function validAttendanceRequest(v){
 return exactKeys(v,["operation","live","sample"])&&validAttendancePayload(v.operation)&&typeof v.live==="boolean"&&(v.sample===null||(v.live&&exactKeys(v.sample,["latitude","longitude","accuracy"])&&validGpsSample(v.sample)));
}
export function toAttendancePayload(row){
 const {id,userId,organizationId,shiftId,kind,capturedAt}=row;
 return {id,userId,organizationId,shiftId,kind,capturedAt};
}
export function matchesAttendanceReceipt(operation,r){
 return validAttendancePayload(operation)&&r&&r.id===operation.id&&r.userId===operation.userId&&r.organizationId===operation.organizationId&&r.shiftId===operation.shiftId&&r.kind===operation.kind&&r.capturedAt===operation.capturedAt&&validIsoTime(r.receivedAt)&&SYNC_STATUSES.includes(r.status)&&SYNC_REASONS.includes(r.reason)&&((r.status==="confirmed"&&uuid(r.eventId))||(r.status!=="confirmed"&&r.eventId===null));
}
function request(req){return new Promise((resolve,reject)=>{req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error??Error("IndexedDB request failed"));});}
function complete(tx){return new Promise((resolve,reject)=>{tx.oncomplete=()=>resolve();tx.onabort=()=>reject(tx.error??Error("Transaction aborted"));tx.onerror=()=>reject(tx.error??Error("Transaction failed"));});}
export function createAttendanceQueue(indexedDB,dbName="sv-attendance-queue-v1"){
 if(!indexedDB)throw Error("IndexedDB unavailable");
 const name="pending_attendance";
 async function operate(mode,fn){
  const open=indexedDB.open(dbName,1);
  open.onupgradeneeded=()=>{const s=open.result.createObjectStore(name,{keyPath:"sequence",autoIncrement:true});s.createIndex("scope","scope");s.createIndex("mark","mark",{unique:true});};
  const db=await request(open);db.onversionchange=()=>db.close();
  try{
   const tx=db.transaction(name,mode),done=complete(tx);done.catch(()=>{});
   try{const result=await fn(tx.objectStore(name));await done;return result;}
   catch(e){try{tx.abort();}catch{}await done.catch(()=>{});throw e;}
  }finally{db.close();}
 }
 return {
  async list(scope){
   const s=makeScope(scope.userId,scope.organizationId);
   return operate("readonly",async store=>(await request(store.index("scope").getAll(s.key))).sort((a,b)=>a.sequence-b.sequence));
  },
  async enqueue(scope,{shiftId,kind:markKind,id=globalThis.crypto.randomUUID(),capturedAt=new Date().toISOString()}){
   const s=makeScope(scope.userId,scope.organizationId);
   const payload={id,userId:s.userId,organizationId:s.organizationId,shiftId,kind:markKind,capturedAt};
   if(!validAttendancePayload(payload))throw Error("Invalid operation");
   const mark=s.key+":"+shiftId+":"+markKind;
   return operate("readwrite",async store=>{
    const existing=await request(store.index("mark").get(mark));
    if(existing)return existing; // The original timestamp and request ID survive duplicate taps/tabs.
    const count=await request(store.index("scope").count(s.key));
    if(count>=MAX_ATTENDANCE_PENDING)throw Error("Queue full");
    const row={...payload,scope:s.key,mark};
    const sequence=await request(store.add(row));
    return {...row,sequence};
   });
  },
  async acknowledge(scope,payload,receipt){
   const s=makeScope(scope.userId,scope.organizationId);
   if(!matchesAttendanceReceipt(payload,receipt)||payload.userId!==s.userId||payload.organizationId!==s.organizationId)throw Error("Receipt mismatch");
   return operate("readwrite",async store=>{
    const row=await request(store.index("mark").get(s.key+":"+payload.shiftId+":"+payload.kind));
    if(!row)return false;
    if(row.id!==payload.id||row.capturedAt!==payload.capturedAt)return false;
    await request(store.delete(row.sequence));return true;
   });
  }
 };
}
// FIFO ordered by database insertion, not by the mutable device clock.
// All statuses in a valid receipt are durably stored; a conflict/review is not a confirmed mark.
export async function syncAttendanceQueue(queue,scope,send,shouldContinue=()=>true,onReceipt=()=>{}){
 let acknowledged=0;
 for(const row of await queue.list(scope)){
  if(!shouldContinue())return {acknowledged,reason:"locked"};
  const payload=toAttendancePayload(row);
  try{
   const result=await send(payload);
   if(!result?.ok)return {acknowledged,reason:result?.reason??"network"};
   if(!matchesAttendanceReceipt(payload,result.receipt))return {acknowledged,reason:"receipt"};
   if(await queue.acknowledge(scope,payload,result.receipt))acknowledged++;
   onReceipt(result.receipt);
  }catch{return {acknowledged,reason:"network"};}
 }
 return {acknowledged,reason:null};
}
