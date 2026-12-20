"use client";
import {createContext,useContext,useCallback,useEffect,useRef,useState} from "react";
import {makeScope} from "../../../guard-queue.mjs";
import {captureAttendanceLocation} from "../../../attendance.mjs";
import {parsePointQr} from "../../../patrol.mjs";
import {decodePatrolImage} from "../../../patrol-scanner.mjs";
import {matchesPatrolReceipt,nextPatrolStep,type PatrolOperation} from "../../../patrol-execution.mjs";
import {GUARD_SIGNAL_KEY,publishGuardContext} from "../../session-signal";
import type {RunOption,RunDetail} from "./types";
import {patrolTime} from "./shared";
import {EvidenceCapture,requestPatrolReport} from "./evidence";
import type {EvidenceState} from "../../../patrol-evidence.mjs";
const errors:Record<string,string>={
 qr_or_request:"El QR no corresponde al siguiente punto, está revocado o el identificador ya se usó. Comprueba la etiqueta.",
 stale:"El recorrido cambió en el servidor. Actualiza la pantalla antes de continuar.",
 state:"El turno o rondín ya no permite esta acción, o todavía no llega la hora del siguiente recorrido. Actualiza la pantalla.",
 limit:"Se alcanzó el límite de rondines del turno.",
 invalid:"Solicitud inválida. Actualiza y vuelve a intentarlo.",
 unavailable:"No se ha confirmado el registro. Reintenta con el mismo identificador o actualiza para consultar el servidor.",
 receipt:"No se pudo verificar el recibo. Reintenta o actualiza para consultar el servidor.",
 network:"No llegó la confirmación. No se contará como visita hasta consultar el servidor.",
};
type Actor={organization:string;actor:string};
function usePatrolSender({organization,actor}:Actor){
 const scope=makeScope(actor,organization),key=scope.key;
 const [ready,setReady]=useState(false),[online,setOnline]=useState(false),[locked,setLocked]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState(""),[retry,setRetry]=useState<PatrolOperation|null>(null);
 const lockedRef=useRef(false),busyRef=useRef(false),requestRef=useRef<PatrolOperation|null>(null),born=useRef(0);
 const lock=useCallback(()=>{lockedRef.current=true;requestRef.current=null;setRetry(null);setLocked(true);},[]);
 useEffect(()=>{
  born.current=performance.now();setReady(true);setOnline(navigator.onLine);
  const network=()=>setOnline(navigator.onLine);
  const storage=(e:StorageEvent)=>{if(e.key===GUARD_SIGNAL_KEY&&e.newValue!==key)lock();};
  const page=(e:PageTransitionEvent)=>{if(e.persisted)lock();};
  let channel:BroadcastChannel|undefined;
  try{channel=new BroadcastChannel(GUARD_SIGNAL_KEY);channel.onmessage=e=>{if(e.data!==key)lock();};}catch{}
  window.addEventListener("storage",storage);window.addEventListener("online",network);window.addEventListener("offline",network);window.addEventListener("pageshow",page);
  publishGuardContext(key);
  const timer=window.setInterval(()=>{if(performance.now()-born.current>24*60*60*1000)lock();},30000);
  return()=>{window.clearInterval(timer);channel?.close();window.removeEventListener("storage",storage);window.removeEventListener("online",network);window.removeEventListener("offline",network);window.removeEventListener("pageshow",page);};
 },[key,lock]);
 async function transmit(op:PatrolOperation){
  if(lockedRef.current)return;
  requestRef.current=op;
  try{
   const response=await fetch("/api/guard/patrol",{method:"POST",headers:{"Content-Type":"application/json"},credentials:"same-origin",cache:"no-store",body:JSON.stringify(op),signal:AbortSignal.timeout(15000)});
   let result:{ok?:boolean;reason?:string;receipt?:unknown};try{result=await response.json();}catch{result={reason:"receipt"};}
   if(lockedRef.current)return;
   if(response.ok&&result.ok&&matchesPatrolReceipt(op,result.receipt)){
    requestRef.current=null;setRetry(null);setMessage("Registro confirmado.");
    if(op.kind==="finish"){setMessage("Rondín cerrado. Generando PDF…");await requestPatrolReport(scope.organizationId,op.runId,true);}
    if(!lockedRef.current)window.location.assign("/guard/patrols/"+result.receipt.runId);return;
   }
   if(response.status===401||response.status===403){lock();return;}
   if(response.status>=500||response.ok||result.reason==="receipt"){
    setRetry(op);setMessage(errors[result.reason??"receipt"]??errors.unavailable);
   }else{requestRef.current=null;setRetry(null);setMessage(errors[result.reason??"invalid"]??errors.invalid);}
  }catch{if(!lockedRef.current){setRetry(op);setMessage(errors.network);}}
 }
 async function send(create:(base:{id:string;userId:string;organizationId:string})=>PatrolOperation|Promise<PatrolOperation>){
  if(!ready||lockedRef.current||busyRef.current||requestRef.current||!navigator.onLine)return;
  busyRef.current=true;setBusy(true);setMessage("");
  try{
   const op=await create({id:crypto.randomUUID(),userId:scope.userId,organizationId:scope.organizationId});
   if(lockedRef.current)return;
   if(!navigator.onLine){setMessage("Se perdió la conexión antes de enviar. Vuelve a leer el punto al reconectar.");return;}
   await transmit(op);
  }catch{if(!lockedRef.current)setMessage("No se pudo preparar la operación. Revisa tu conexión y vuelve a intentarlo.");}
  finally{busyRef.current=false;setBusy(false);}
 }
 async function retrySend(){
  if(!requestRef.current||busyRef.current||lockedRef.current||!navigator.onLine)return;
  busyRef.current=true;setBusy(true);
  try{await transmit(requestRef.current);}finally{busyRef.current=false;setBusy(false);}
 }
 return {ready,online,locked,busy,message,retry,send,retrySend};
}
type Sender=ReturnType<typeof usePatrolSender>;
const PatrolContext=createContext<Sender|null>(null);
function useSender(){const sender=useContext(PatrolContext);if(!sender)throw Error("Missing patrol session");return sender;}
export function PatrolSession({actor,organization,children}:Actor&{children:React.ReactNode}){
 const sender=usePatrolSender({actor,organization});
 if(sender.locked)return <LockNotice/>;
 return <PatrolContext.Provider value={sender}>{children}</PatrolContext.Provider>;
}
function LockNotice(){return <section className="card"><h2>Sesión o empresa cambió</h2><p>Verifica tu acceso antes de continuar.</p><a className="guard-primary" href="/account">Verificar sesión</a></section>;}
function Connection({sender}:{sender:Sender}){return <><p className="muted">{sender.online?"Conexión disponible.":"Sin conexión: no se permite registrar rondines en esta fase."}</p>{sender.message&&<p role="status" className="notice">{sender.message}</p>}{sender.retry&&<div className="patrol-actions"><button disabled={!sender.online||sender.busy} onClick={()=>void sender.retrySend()}>Reintentar el mismo registro</button><a className="nav-link" href="/guard/patrols">Consultar estado en el servidor</a></div>}</>;}
export function StartPatrols({options,active,configured}:{options:RunOption[];active:string|null;configured:boolean}){
 const sender=useSender();
 if(sender.locked)return <LockNotice/>;
 return <section className="card section-card patrol-options"><div className="split-title"><h2>Recorridos de mi turno</h2><span className={"state-pill "+(sender.online?"positive":"warning")}>{sender.online?"En línea":"Sin conexión"}</span></div>
 <Connection sender={sender}/>
 {!configured&&<p className="notice" role="alert">Falta configurar el servidor de evidencias. Contacta a administración antes de comenzar un rondín.</p>}
 {active&&<a className="guard-primary" href={"/guard/patrols/"+active}>Continuar rondín abierto</a>}
 {!options.length&&!active&&<p className="muted">No hay recorridos disponibles. Verifica que tu entrada esté confirmada, tu turno siga vigente y existan recorridos activos para tu puesto. <a href="/guard/shifts">Mis turnos</a></p>}
 {options.length>500&&<p className="notice">Se muestran hasta 500 recorridos del puesto.</p>}
 <div className="patrol-option-list">{options.slice(0,500).map(opt=><article key={opt.shift_id+":"+opt.route_id} className="patrol-option"><div><strong>{opt.route_name}</strong><p className="muted">{opt.site_name} · {opt.post_name} · {opt.total_points} puntos · Cada {opt.interval_minutes} min</p><small>Disponible desde {patrolTime(opt.due_at,opt.time_zone)} · Versión {opt.route_version}</small></div><button disabled={!sender.ready||!sender.online||sender.busy||!!sender.retry||!!active||!opt.can_start||!configured} onClick={()=>void sender.send(base=>({...base,kind:"start",shiftId:opt.shift_id,routeId:opt.route_id,revisionId:opt.revision_id}))}>{sender.busy?"Procesando…":active?"Hay un rondín abierto":opt.can_start?"Iniciar rondín":"Aún no programado"}</button></article>)}</div>
 <a className="nav-link" href="/guard/patrols">Actualizar disponibilidad</a>
 </section>;
}
export function PatrolControls({run,evidence,organization,configured}:{run:RunDetail;evidence:EvidenceState;organization:string;configured:boolean}){
 const sender=useSender(),next=nextPatrolStep(run.steps),missing=run.steps.find(s=>s.visit_id!==null&&!evidence.positions.includes(s.position));
 const [qr,setQr]=useState(""),[reading,setReading]=useState(false),[scanError,setScanError]=useState(""),[confirm,setConfirm]=useState(false);
 const readBusy=useRef(false);
 async function read(file?:File){
  if(!file||readBusy.current||sender.busy||sender.locked||sender.retry)return;
  readBusy.current=true;setReading(true);setQr("");setScanError("");
  try{
   const {default:jsQR}=await import("jsqr"),decoded=await decodePatrolImage(file,jsQR);
   if(!decoded||!parsePointQr(decoded))throw Error();
   setQr(decoded);
  }catch{setScanError("No se reconoció una etiqueta válida de punto. Vuelve a fotografiar el QR con buena iluminación.");}
  finally{readBusy.current=false;setReading(false);}
 }
 if(sender.locked)return <LockNotice/>;
 if(!run.can_operate&&!run.can_interrupt)return null;
 const disabled=!sender.ready||!sender.online||sender.busy||reading||!!sender.retry;
 return <section className="card section-card patrol-control"><Connection sender={sender}/>
 {run.can_operate&&missing&&<EvidenceCapture key={missing.position} organization={organization} runId={run.run_id} position={missing.position} pointName={missing.name} disabled={disabled||!configured}/>}
 {run.can_operate&&next&&(!evidence.required||!missing)&&<><div className="patrol-next-title"><small>Siguiente punto · {next.position} de {run.total_points}</small><h2>{next.point_code} · {next.name}</h2><p>{next.instructions}</p></div>
 <p className="muted">Escanea el QR de este punto y registra su ubicación puntual. La imagen del QR se procesa localmente. Después de registrar el punto se solicitará la fotografía de evidencia.</p>
 <div className="form"><label>Leer QR desde cámara o imagen<input type="file" accept="image/*" capture="environment" disabled={disabled} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>{reading&&<p role="status">Leyendo etiqueta…</p>}{scanError&&<p role="alert" className="notice">{scanError}</p>}
 <label>Contenido leído / lector externo<input value={qr} onChange={e=>setQr(e.target.value)} maxLength={80} autoComplete="off" spellCheck={false} disabled={disabled} placeholder="SV-POINT:v1:…"/></label>
 <button disabled={disabled||!parsePointQr(qr)||!configured} onClick={()=>void sender.send(async base=>({...base,kind:"visit",runId:run.run_id,position:next.position,qr,sample:await captureAttendanceLocation(navigator.geolocation)}))}>{sender.busy?"Obteniendo GPS y confirmando…":"Registrar punto con GPS"}</button></div>
 <p className="muted">Si el GPS no está disponible, se registrará la lectura con ubicación pendiente de revisión.</p></>}
 {run.can_operate&&!next&&(!evidence.required||!missing)&&<div className="patrol-actions"><h2>Todos los puntos registrados</h2><p>{run.unverified_points?run.unverified_points+" puntos requieren revisión de GPS.":"Todos los puntos tienen un resultado dentro del radio."}</p><button disabled={disabled||!configured} onClick={()=>void sender.send(base=>({...base,kind:"finish",runId:run.run_id,complete:true}))}>Finalizar rondín</button></div>}
 {!run.can_operate&&run.status==="in_progress"&&<p className="notice">La asignación ya no está vigente. No puedes registrar más puntos.</p>}
 {run.can_interrupt&&<details className="patrol-interrupt"><summary>{run.status==="incomplete"?"Confirmar cierre incompleto":"Interrumpir como incompleto"}</summary><div className="form"><p>Se conservarán los puntos registrados. No se marcará como completado.</p><label className="check-label"><input type="checkbox" checked={confirm} onChange={e=>setConfirm(e.target.checked)} disabled={disabled}/>Confirmo el cierre incompleto</label><button className="secondary" disabled={disabled||!confirm} onClick={()=>void sender.send(base=>({...base,kind:"finish",runId:run.run_id,complete:false}))}>Cerrar incompleto</button></div></details>}
 </section>;
}
