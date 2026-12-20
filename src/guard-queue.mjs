import { isUuid } from "./identity.mjs";
export const GUARD_ROLES = Object.freeze(["guard","supervisor"]);
export const CHECK_KIND = "connectivity_check";
export const MAX_PENDING = 250;
export const canUseGuardWorkspace = role => GUARD_ROLES.includes(role);
export function makeScope(userId, organizationId) {
  if (!isUuid(userId) || !isUuid(organizationId)) throw new Error("Invalid scope");
  return Object.freeze({ userId:userId.toLowerCase(), organizationId:organizationId.toLowerCase(),
    key:userId.toLowerCase()+":"+organizationId.toLowerCase() });
}
export function validIsoTime(time) {
  if(typeof time!=="string" || time.length!==24) return false;
  try {return new Date(time).toISOString()===time;} catch {return false;}
}
export function validCheckPayload(value) {
  return Boolean(value && typeof value==="object" && Object.keys(value).length===5 &&
    value.kind===CHECK_KIND && isUuid(value.id) && isUuid(value.userId) && isUuid(value.organizationId) &&
    validIsoTime(value.capturedAt));
}
export function toPayload(record){
  const {id,userId,organizationId,kind,capturedAt}=record;
  return {id,userId,organizationId,kind,capturedAt};
}
export function matchesReceipt(scope,id,value){
  return Boolean(value && typeof value==="object" && value.id===id && value.userId===scope.userId &&
    value.organizationId===scope.organizationId && validIsoTime(value.receivedAt));
}
function requestResult(request){
  return new Promise((resolve,reject)=>{
    request.onsuccess=()=>resolve(request.result);
    request.onerror=()=>reject(request.error??new Error("IndexedDB request failed"));
  });
}
function completion(tx){
  return new Promise((resolve,reject)=>{
    tx.oncomplete=()=>resolve();
    tx.onabort=()=>reject(tx.error??new Error("IndexedDB transaction aborted"));
    tx.onerror=()=>reject(tx.error??new Error("IndexedDB transaction failed"));
  });
}
export function createGuardQueue(indexedDB,dbName="sv-guard-queue-v1"){
  if(!indexedDB)throw new Error("IndexedDB unavailable");
  const storeName="pending_checks";
  async function open(){
    const req=indexedDB.open(dbName,1);
    req.onupgradeneeded=()=>{
      const store=req.result.createObjectStore(storeName,{keyPath:"key"});
      store.createIndex("scope","scope",{unique:false});
    };
    const db=await requestResult(req);
    db.onversionchange=()=>db.close();
    return db;
  }
  async function operate(mode,fn){
    const db=await open();
    try{
      const tx=db.transaction(storeName,mode),done=completion(tx);
      // Handle aborts even while an individual request is still outstanding.
      done.catch(()=>{});
      try{
        const result=await fn(tx.objectStore(storeName));
        await done;
        return result;
      }catch(error){
        try{tx.abort();}catch{}
        await done.catch(()=>{});
        throw error;
      }
    }finally{db.close();}
  }
  return {
    async list(scope){
      const normalized=makeScope(scope.userId,scope.organizationId);
      return operate("readonly",async store=>{
        const rows=await requestResult(store.index("scope").getAll(normalized.key));
        return rows.sort((a,b)=>a.capturedAt.localeCompare(b.capturedAt)||a.id.localeCompare(b.id));
      });
    },
    async enqueue(scope,{id=globalThis.crypto.randomUUID(),capturedAt=new Date().toISOString()}={}){
      const normalized=makeScope(scope.userId,scope.organizationId);
      const payload={id:id.toLowerCase(),userId:normalized.userId,organizationId:normalized.organizationId,kind:CHECK_KIND,capturedAt};
      if(!validCheckPayload(payload))throw new Error("Invalid diagnostic");
      const record={...payload,key:normalized.key+":"+payload.id,scope:normalized.key};
      await operate("readwrite",async store=>{
        const count=await requestResult(store.index("scope").count(normalized.key));
        if(count>=MAX_PENDING)throw new Error("Queue limit reached");
        await requestResult(store.add(record));
      });
      return record;
    },
    async acknowledge(scope,id,receipt){
      const normalized=makeScope(scope.userId,scope.organizationId);
      if(!isUuid(id)||!matchesReceipt(normalized,id,receipt))throw new Error("Receipt does not match queued record");
      return operate("readwrite",async store=>{
        const key=normalized.key+":"+id;
        const record=await requestResult(store.get(key));
        if(!record)return false;
        await requestResult(store.delete(key));
        return true;
      });
    },
  };
}
// Only delete after an exact receipt. Stop at first failed send, preserving every unconfirmed item.
export async function syncGuardQueue(queue,scope,send,shouldContinue=()=>true){
  const pending=await queue.list(scope);
  let confirmed=0;
  for(const record of pending){
    if(!shouldContinue())return {confirmed,reason:"locked"};
    try{
      const result=await send(toPayload(record));
      if(!result?.ok)return {confirmed,reason:result?.reason??"network"};
      if(!matchesReceipt(scope,record.id,result.receipt))return {confirmed,reason:"receipt"};
      if(await queue.acknowledge(scope,record.id,result.receipt))confirmed++;
    }catch{return {confirmed,reason:"network"};}
  }
  return {confirmed,reason:null};
}
