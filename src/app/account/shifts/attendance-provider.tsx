"use client";
import { createContext,useCallback,useContext,useEffect,useMemo,useRef,useState } from "react";
import { useRouter } from "next/navigation";
import { makeScope } from "../../../guard-queue.mjs";
import { GUARD_SIGNAL_KEY,publishGuardContext } from "../../session-signal";
import { createAttendanceQueue,MAX_ATTENDANCE_PENDING,syncAttendanceQueue,type AttendanceQueue,type AttendanceRecord,type AttendanceReceipt,type AttendancePayload,type SyncResult,type AttendanceStatus } from "../../../attendance-queue.mjs";
import type { GpsSample } from "../../../attendance.mjs";
import type { Operation } from "./operation-types";
type Mark={shiftId:string;kind:"in"|"out";status:AttendanceStatus;reason:string;id:string;capturedAt:string};
type Context={ready:boolean;busy:boolean;online:boolean;now:number;rows:AttendanceRecord[];marks:Mark[];enqueue:(shiftId:string,kind:"in"|"out",sample:GpsSample|null,live:boolean)=>Promise<boolean>};
const AttendanceContext=createContext<Context|null>(null);
export function useAttendanceQueue(){const value=useContext(AttendanceContext);if(!value)throw Error("Attendance provider missing");return value;}
const errors:Record<string,string>={network:"No se obtuvo recibo. Los pendientes siguen en este dispositivo.",unavailable:"Servidor no disponible. Los pendientes se conservan.",receipt:"Recibo inválido. No se eliminó la operación.",payload_conflict:"Una solicitud no coincide con su registro original. Consulta a administración; la cola sigue guardada.",invalid:"Operación inválida. Consulta a administración; no se descartó.",scope:"Sesión o empresa no autorizada; se conservan los pendientes.",session:"Vuelve a iniciar sesión para recuperar tu cola.",origin:"Origen no autorizado; se conservan los pendientes.",locked:"Interfaz bloqueada."};
export function AttendanceProvider({organization,actor,operations,children}:{organization:string;actor:string;operations:Operation[];children:React.ReactNode}){
 const router=useRouter(),scope=useMemo(()=>makeScope(actor,organization),[actor,organization]);
 const queueRef=useRef<AttendanceQueue|null>(null),busyRef=useRef(false),lockedRef=useRef(false);
 const [rows,setRows]=useState<AttendanceRecord[]>([]),[receipts,setReceipts]=useState<AttendanceReceipt[]>([]);
 const [ready,setReady]=useState(false),[busy,setBusy]=useState(false),[online,setOnline]=useState(false),[locked,setLocked]=useState(false),[message,setMessage]=useState(""),[now,setNow]=useState(0);
 const born=useRef(0);
 const marks=useMemo(()=>{
  const byId=new Map<string,Mark>();
  for(const r of receipts)byId.set(r.id,{id:r.id,shiftId:r.shiftId,kind:r.kind,status:r.status,reason:r.reason,capturedAt:r.capturedAt});
  for(const r of operations)byId.set(r.request_id,{id:r.request_id,shiftId:r.shift_id,kind:r.kind,status:r.status,reason:r.reason,capturedAt:r.captured_at});
  return [...byId.values()];
 },[operations,receipts]);
 const lock=useCallback(()=>{lockedRef.current=true;setLocked(true);setRows([]);setReceipts([]);},[]);
 const refresh=useCallback(async()=>{const q=queueRef.current;if(q&&!lockedRef.current){const list=await q.list(scope);if(!lockedRef.current)setRows(list);}},[scope]);
 const sync=useCallback(async(livePayload?:{id:string;sample:GpsSample|null})=>{
  const q=queueRef.current;if(!q||busyRef.current||lockedRef.current||!navigator.onLine)return;
  busyRef.current=true;setBusy(true);setMessage("");
  try{
   const result=await syncAttendanceQueue(q,scope,async(operation:AttendancePayload)=>{
    const live=livePayload?.id===operation.id;
    const response=await fetch("/api/guard/attendance",{method:"POST",credentials:"same-origin",cache:"no-store",headers:{"Content-Type":"application/json"},body:JSON.stringify({operation,live,sample:live?livePayload?.sample??null:null}),signal:AbortSignal.timeout(12000)});
    let body:SyncResult;try{body=await response.json();}catch{return {ok:false,reason:"receipt"};}
    if(!response.ok)return {ok:false,reason:body.ok?"receipt":body.reason};
    return body;
   },()=>!lockedRef.current,r=>{if(!lockedRef.current)setReceipts(old=>[r,...old.filter(x=>x.id!==r.id)].slice(0,500));});
   if(!lockedRef.current){
    if(result.reason&&["scope","session","origin"].includes(result.reason)){setMessage(errors[result.reason]);lock();}
    else if(result.reason)setMessage(errors[result.reason]??errors.network);
    else if(result.acknowledged)setMessage("Operaciones entregadas. Revisa el estado: recibido no significa confirmado.");
    await refresh();
    if(result.acknowledged&&!lockedRef.current)router.refresh();
   }
  }catch{if(!lockedRef.current)setMessage("No se pudo consultar la cola. No se descartaron operaciones.");}
  finally{busyRef.current=false;setBusy(false);}
 },[scope,lock,refresh,router]);
 useEffect(()=>{
  let active=true;born.current=performance.now();setNow(Date.now());setOnline(navigator.onLine);
  const onNetwork=()=>{setOnline(navigator.onLine);setNow(Date.now());if(navigator.onLine)void sync();};
  const onStorage=(event:StorageEvent)=>{if(event.key===GUARD_SIGNAL_KEY&&event.newValue!==scope.key)lock();};
  const onPageShow=(event:PageTransitionEvent)=>{if(event.persisted)lock();};
  let channel:BroadcastChannel|undefined;
  try{channel=new BroadcastChannel(GUARD_SIGNAL_KEY);channel.onmessage=event=>{if(event.data!==scope.key)lock();};}catch{}
  window.addEventListener("storage",onStorage);window.addEventListener("online",onNetwork);window.addEventListener("offline",onNetwork);window.addEventListener("pageshow",onPageShow);
  publishGuardContext(scope.key);
  const timer=window.setInterval(()=>{if(lockedRef.current)return;if(performance.now()-born.current>24*60*60*1000){lock();return;}setNow(Date.now());void refresh().catch(()=>{});if(navigator.onLine)void sync();},30000);
  try{queueRef.current=createAttendanceQueue(window.indexedDB);refresh().then(()=>{if(active&&!lockedRef.current){setReady(true);if(navigator.onLine)void sync();}}).catch(()=>{if(active)setMessage("No se puede usar la cola local. No se permite capturar sin confirmar almacenamiento.");});}
  catch{setMessage("El almacenamiento local no está disponible.");}
  return()=>{active=false;window.clearInterval(timer);channel?.close();window.removeEventListener("storage",onStorage);window.removeEventListener("online",onNetwork);window.removeEventListener("offline",onNetwork);window.removeEventListener("pageshow",onPageShow);};
 },[scope,lock,refresh,sync]);
 const enqueue=useCallback(async(shiftId:string,kind:"in"|"out",sample:GpsSample|null,live:boolean)=>{
  if(!queueRef.current||busyRef.current||lockedRef.current||performance.now()-born.current>24*60*60*1000)return false;
  busyRef.current=true;setBusy(true);
  let id:string;let row:AttendanceRecord;
  try{
   id=crypto.randomUUID();row=await queueRef.current.enqueue(scope,{shiftId,kind,id,capturedAt:new Date().toISOString()});
   if(!lockedRef.current){setMessage("Marca guardada en este dispositivo. Pendiente de recibo.");await refresh();}
  }catch{if(!lockedRef.current)setMessage("No se pudo confirmar el guardado local. Revisa el espacio disponible y reintenta.");return false;}
  finally{busyRef.current=false;setBusy(false);}
  if(navigator.onLine&&!lockedRef.current)void sync(live&&row.id===id?{id,sample}:undefined);
  return true;
 },[scope,refresh,sync]);
 if(locked)return <section className="card"><h2>Interfaz bloqueada</h2><p className="muted">Las marcas locales permanecen guardadas. Vuelve a conectarte con la misma cuenta y empresa.</p><a className="guard-primary" href="/account">Verificar sesión</a></section>;
 return <AttendanceContext.Provider value={{ready,busy,online,now,rows,marks,enqueue}}>
  <section className="card attendance-sync-panel"><div className="split-title"><h2>Sincronización de asistencia</h2><span className={"state-pill "+(online?"positive":"warning")}>{online?"Red disponible":"Sin conexión"}</span></div>
   <div className="shift-schedule"><div><small>Pendientes locales</small><strong>{ready?rows.length:"—"} / {MAX_ATTENDANCE_PENDING}</strong></div><div><small>Recibidas para revisión / conflicto</small><strong>{marks.filter(m=>["pending_review","conflict"].includes(m.status)).length}</strong></div></div>
   <p className="muted">Los pendientes se conservan en este navegador. Mantén abierta esta pantalla verificada si pierdes internet; al reabrir sin internet no se mostrará información privada. Las marcas offline deben ser revisadas por administración.</p>
   <button className="secondary" disabled={!ready||busy||!online||!rows.length} onClick={()=>void sync()}>{busy?"Procesando…":"Sincronizar pendientes"}</button>
   <button className="secondary" onClick={()=>{lock();publishGuardContext(null);}}>Bloquear interfaz</button>
   {message&&<p role="status" className="notice">{message}</p>}
  </section>
  {rows.length>0&&<section className="card section-card"><h2>Pendientes en este dispositivo</h2><ul className="admin-list">{rows.map(r=><li key={r.id}><strong>{r.kind==="in"?"Entrada":"Salida"} · {new Date(r.capturedAt).toLocaleString("es-MX")}</strong><small>Turno {r.shiftId.slice(0,8)} · sin recibo del servidor</small></li>)}</ul></section>}
  {children}
 </AttendanceContext.Provider>;
}
