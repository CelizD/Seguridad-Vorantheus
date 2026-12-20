"use client";
import {useCallback,useEffect,useRef,useState} from "react";
import {makeScope} from "../../../guard-queue.mjs";
import {createPatrolQueue,operationItem,photoItem,syncPatrolQueue,type PatrolItem,type PatrolRow} from "../../../patrol-queue.mjs";
import type {PatrolOperation} from "../../../patrol-execution.mjs";
import {GUARD_SIGNAL_KEY,publishGuardContext} from "../../session-signal";
const conflicts=new Set(["state","stale","qr_or_request","invalid","image","limit"]);
const reasons:Record<string,string>={
 network:"Sin confirmación del servidor. Los registros locales se conservan.",receipt:"El recibo no coincidió. Se conserva la operación original.",
 unavailable:"Servidor no disponible. Se reintentará al recuperar conexión.",config:"El servidor de evidencias no está configurado.",
 scope:"Sesión o permisos no disponibles. Vuelve a verificar tu acceso.",session:"Sesión vencida. Inicia sesión con la misma cuenta y empresa.",
 state:"El turno o rondín cambió o terminó. No se pueden confirmar estos registros automáticamente.",
 stale:"La secuencia cambió en el servidor. Revisa con tu supervisor.",qr_or_request:"QR inválido, revocado o incompatible. Revisa con tu supervisor.",
 invalid:"La operación ya no es válida. Revisa con tu supervisor.",image:"La imagen no pudo validarse. Revisa con tu supervisor.",
 limit:"Se alcanzó un límite del servidor.",pdf:"No se confirmó el PDF. Se conserva la solicitud para reintentar."
};
async function transmit(item:PatrolItem,signal:AbortSignal){
 let response:Response;
 if(item.type==="operation")response=await fetch("/api/guard/patrol",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({operation:item.operation,capturedAt:item.capturedAt,offline:item.offline}),credentials:"same-origin",cache:"no-store",signal});
 else if(item.type==="photo")response=await fetch("/api/guard/patrol-evidence?"+new URLSearchParams({org:item.organizationId,run:item.runId,position:String(item.position),request:item.id,redactions:String(item.redactions)}),{method:"POST",headers:{"Content-Type":"image/jpeg"},body:item.blob,credentials:"same-origin",cache:"no-store",signal});
 else response=await fetch("/api/guard/patrol-report",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({organizationId:item.organizationId,runId:item.runId,own:true}),credentials:"same-origin",cache:"no-store",signal});
 let data;try{data=await response.json();}catch{return {ok:false,reason:"receipt"};}
 if(response.status===401)return {ok:false,reason:"session"};
 if(response.status===403)return {ok:false,reason:"scope"};
 return response.ok&&data.ok?{ok:true,receipt:item.type==="report"?data.report:data.receipt}:{ok:false,reason:data.reason??"unavailable"};
}
export function usePatrolQueue({organization,actor,runId}:{organization:string;actor:string;runId?:string}){
 const scope=makeScope(actor,organization),key=scope.key;
 const [ready,setReady]=useState(false),[online,setOnline]=useState(false),[locked,setLocked]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState(""),[rows,setRows]=useState<PatrolRow[]>([]),[projectRows,setProjectRows]=useState<PatrolRow[]>([]),[conflict,setConflict]=useState(false),[storageError,setStorageError]=useState(false);
 const live=useRef(false),lockedRef=useRef(false),busyRef=useRef(false),born=useRef(0),abort=useRef<AbortController|null>(null),conflictRef=useRef(false),pendingRef=useRef<PatrolRow[]>([]),channel=useRef<BroadcastChannel|null>(null);
 const lock=useCallback(()=>{lockedRef.current=true;abort.current?.abort();setLocked(true);setRows([]);setProjectRows([]);},[]);
 const remember=useCallback((next:PatrolRow[])=>{if(!live.current||lockedRef.current)return;pendingRef.current=next;setRows(next);setProjectRows(previous=>Array.from(new Map([...previous,...next].map(r=>[r.sequence,r])).values()).sort((a,b)=>a.sequence-b.sequence));},[]);
 const sync=useCallback(async(manual=false)=>{
  if(!live.current||lockedRef.current||busyRef.current||!navigator.onLine||(!manual&&conflictRef.current))return;
  busyRef.current=true;setBusy(true);setMessage("");let navigate=false,target:string|undefined;
  try{
   const queue=createPatrolQueue(indexedDB),pending=await queue.list(scope);remember(pending);
   if(!pending.length)return;
   // A pending run must be opened in its own authorized detail, except a lost start receipt.
   target=pending[0].item.runId;
   if(target!==runId&&!(runId===undefined&&pending[0].item.type==="operation"&&pending[0].item.operation.kind==="start")){setMessage("Abre el rondín pendiente para recuperar y sincronizar sus registros.");return;}
   const perform=async()=>{
    if(!live.current||lockedRef.current)return;
    const controller=new AbortController();abort.current=controller;
    const result=await syncPatrolQueue(queue,scope,item=>transmit(item,AbortSignal.any([controller.signal,AbortSignal.timeout(item.type==="report"?55000:25000)])),()=>live.current&&!lockedRef.current&&navigator.onLine);
    if(!live.current||lockedRef.current)return;
    const remaining=await queue.list(scope);remember(remaining);
    if(result.reason==="session"||result.reason==="scope"){lock();return;}
    conflictRef.current=!!result.reason&&conflicts.has(result.reason);setConflict(conflictRef.current);
    if(result.reason){setMessage(reasons[result.reason]??"No se confirmó el envío. Los registros locales siguen pendientes.");return;}
    if(!remaining.length){navigate=true;setMessage("Registros confirmados.");}
   };
   // Multiple tabs can capture; serialize transmission where Web Locks is supported.
   if(navigator.locks)await navigator.locks.request("sv-patrol-sync:"+key,{ifAvailable:true},async acquired=>{if(acquired)await perform();else setMessage("Otro dispositivo de esta sesión local está sincronizando. Actualiza en unos segundos.");});
   else await perform();
  }catch{if(live.current&&!lockedRef.current){setStorageError(true);setMessage("No se pudo recuperar la cola local. No captures más registros hasta verificar el almacenamiento.");}}
  finally{busyRef.current=false;if(live.current&&!lockedRef.current){setBusy(false);if(navigate&&target){channel.current?.postMessage("refresh");window.location.assign("/guard/patrols/"+target);}}}
 },[key,runId,lock,remember]); // scope identity is stable for the mounted session key
 useEffect(()=>{
  live.current=true;born.current=performance.now();setOnline(navigator.onLine);
  const network=()=>{setOnline(navigator.onLine);if(navigator.onLine)void sync();};
  const storage=(e:StorageEvent)=>{if(e.key===GUARD_SIGNAL_KEY&&e.newValue!==key)lock();};
  const page=(e:PageTransitionEvent)=>{if(e.persisted)lock();};
  let session:BroadcastChannel|undefined;
  try{session=new BroadcastChannel(GUARD_SIGNAL_KEY);session.onmessage=e=>{if(e.data!==key)lock();};channel.current=new BroadcastChannel("sv-patrol-queue:"+key);channel.current.onmessage=()=>{if(!lockedRef.current){setConflict(true);conflictRef.current=true;setMessage("Otra pestaña modificó este rondín. Reconecta y actualiza para evitar una secuencia duplicada.");}};}catch{}
  window.addEventListener("storage",storage);window.addEventListener("online",network);window.addEventListener("offline",network);window.addEventListener("pageshow",page);publishGuardContext(key);
  void Promise.resolve().then(()=>createPatrolQueue(indexedDB).list(scope)).then(next=>{if(!live.current||lockedRef.current)return;remember(next);setReady(true);if(next.length&&navigator.onLine)void sync();}).catch(()=>{if(live.current){setStorageError(true);setMessage("No se pudo abrir el almacenamiento local. Habilita IndexedDB antes de continuar.");}});
  const timer=window.setInterval(()=>{if(performance.now()-born.current>24*60*60*1000)lock();else if(pendingRef.current.length&&navigator.onLine)void sync();},30000);
  return()=>{live.current=false;abort.current?.abort();window.clearInterval(timer);session?.close();channel.current?.close();channel.current=null;window.removeEventListener("storage",storage);window.removeEventListener("online",network);window.removeEventListener("offline",network);window.removeEventListener("pageshow",page);};
 },[key,lock,remember,sync]);
 async function enqueue(item:PatrolItem){
  const queue=createPatrolQueue(indexedDB);
  const saved=await queue.enqueue(scope,item);if(!live.current||lockedRef.current)return false;
  remember(await queue.list(scope));if(!live.current||lockedRef.current)return false;
  channel.current?.postMessage("changed");
  setMessage(saved.item.id!==item.id?"Se recuperó el registro local anterior.":navigator.onLine?"Guardado localmente; esperando confirmación.":"Guardado en este dispositivo; pendiente de sincronización.");
  return true;
 }
 async function send(create:(base:{id:string;userId:string;organizationId:string})=>PatrolOperation|Promise<PatrolOperation>){
  if(!ready||lockedRef.current||busyRef.current||conflictRef.current||storageError)return;
  busyRef.current=true;setBusy(true);setMessage("");let saved=false;
  try{
   const offline=!navigator.onLine,capturedAt=new Date().toISOString(),op=await create({id:crypto.randomUUID(),userId:scope.userId,organizationId:scope.organizationId});
   if(!live.current||lockedRef.current)return;
   if(op.kind==="start"&&(offline||!navigator.onLine)){setMessage("Inicia el rondín con conexión para confirmar el turno y la ruta.");return;}
   saved=await enqueue(operationItem(op,offline||!navigator.onLine||(op.kind!=="start"&&pendingRef.current.length>0),capturedAt));
  }catch{if(live.current&&!lockedRef.current)setMessage("No se guardó la operación local. No avances hasta resolver el almacenamiento.");}
  finally{busyRef.current=false;if(live.current&&!lockedRef.current)setBusy(false);}
  if(saved&&navigator.onLine)void sync();
 }
 async function savePhoto(run:string,position:number,redactions:number,blob:Blob){
  if(!ready||lockedRef.current||busyRef.current||conflictRef.current||storageError)return false;
  busyRef.current=true;setBusy(true);let saved=false;
  try{saved=await enqueue(photoItem(scope,run,position,redactions,blob));}
  catch{if(live.current&&!lockedRef.current)setMessage("La fotografía no quedó guardada. Conserva la vista previa y reintenta.");}
  finally{busyRef.current=false;if(live.current&&!lockedRef.current)setBusy(false);}
  if(saved&&navigator.onLine)void sync();return saved;
 }
 async function discard(){
  if(runId!==undefined||!ready||lockedRef.current||busyRef.current||!navigator.onLine||!rows.length)return;
  if(!window.confirm("¿Descartar estos registros locales sin confirmación? Esta acción no puede deshacerse."))return;
  busyRef.current=true;setBusy(true);
  try{
   const remove=async()=>{const q=createPatrolQueue(indexedDB);await q.discard(scope,rows[0].item.runId,rows.map(r=>r.sequence));if(live.current&&!lockedRef.current){channel.current?.postMessage("refresh");window.location.assign("/guard/patrols");}};
   if(navigator.locks)await navigator.locks.request("sv-patrol-sync:"+key,{ifAvailable:true},async acquired=>{if(acquired&&!lockedRef.current)await remove();else setMessage("Hay una sincronización activa. Espera y actualiza.");});
   else await remove();
  }catch{if(live.current&&!lockedRef.current)setMessage("No se descartó: la cola pudo cambiar. Actualiza antes de volver a intentarlo.");}
  finally{busyRef.current=false;if(live.current&&!lockedRef.current)setBusy(false);}
 }
 return {ready:ready&&!storageError,online,locked,busy,message,rows,projectRows,conflict,send,savePhoto,discard,sync:()=>sync(true)};
}
