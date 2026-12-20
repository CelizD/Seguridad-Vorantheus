"use client";
import {createContext,useContext,useEffect,useRef,useState} from "react";
import {captureAttendanceLocation} from "../../../attendance.mjs";
import {parsePointQr} from "../../../patrol.mjs";
import jsQR from "jsqr";
import {decodePatrolImage} from "../../../patrol-scanner.mjs";
import type {RunOption,RunDetail} from "./types";
import {patrolTime} from "./shared";
import {EvidenceCapture,ReportActions} from "./evidence";
import type {EvidenceState} from "../../../patrol-evidence.mjs";
import {usePatrolQueue} from "./queue-client";
import {projectPatrol} from "../../../patrol-queue.mjs";
type Actor={organization:string;actor:string;runId?:string};
type Sender=ReturnType<typeof usePatrolQueue>;
const PatrolContext=createContext<Sender|null>(null);
function useSender(){const sender=useContext(PatrolContext);if(!sender)throw Error("Missing patrol session");return sender;}
export function PatrolSession({actor,organization,runId,children}:Actor&{children:React.ReactNode}){
 const sender=usePatrolQueue({actor,organization,runId});
 if(sender.locked)return <LockNotice/>;
 return <PatrolContext.Provider value={sender}>{children}</PatrolContext.Provider>;
}
function LockNotice(){return <section className="card"><h2>Sesión o empresa cambió</h2><p>Verifica tu acceso antes de continuar.</p><a className="guard-primary" href="/account">Verificar sesión</a></section>;}
function Connection({sender,runId}:{sender:Sender;runId?:string}){
 const pending=sender.rows[0]?.item.runId;const [discard,setDiscard]=useState(false);
 return <><p className="muted">{sender.online?"Conexión disponible.":"Sin conexión: puedes continuar un rondín ya iniciado y abierto en esta pantalla."}</p>
 {sender.rows.length>0&&<div className="notice"><strong>{sender.rows.length} registros locales pendientes</strong><p>No cuentan como confirmados hasta recibir el recibo. Conserva el almacenamiento del navegador. Los registros sólo se sincronizan con la misma cuenta y empresa.</p>{pending!==runId&&<a className="nav-link" href={"/guard/patrols/"+pending}>Abrir rondín pendiente</a>}<button className="secondary" disabled={!sender.online||sender.busy} onClick={()=>void sender.sync()}>Sincronizar pendientes</button>{runId===undefined&&sender.online&&<details><summary>Resolver registros que no pueden sincronizarse</summary><p>Antes de descartar, comunica el incidente a tu supervisor. Se eliminarán los pendientes de este equipo. No se borran registros oficiales: un envío anterior podría haberse confirmado sin que llegara su recibo.</p><label className="check-label"><input type="checkbox" checked={discard} onChange={e=>setDiscard(e.target.checked)} disabled={sender.busy}/>Entiendo que los registros no confirmados se perderán.</label><button className="secondary" disabled={!discard||sender.busy} onClick={()=>void sender.discard()}>Descartar los {sender.rows.length} pendientes</button></details>}</div>}
 {sender.message&&<p role="status" className="notice">{sender.message}</p>}{sender.conflict&&<p className="notice" role="alert">Conflicto: no se borrarán registros ni se avanzará automáticamente. Consulta a tu supervisor y actualiza con conexión.</p>}</>;
}
export function StartPatrols({options,active,configured}:{options:RunOption[];active:string|null;configured:boolean}){
 const sender=useSender();
 if(sender.locked)return <LockNotice/>;
 return <section className="card section-card patrol-options"><div className="split-title"><h2>Recorridos de mi turno</h2><span className={"state-pill "+(sender.online?"positive":"warning")}>{sender.online?"En línea":"Sin conexión"}</span></div>
 <Connection sender={sender}/>
 {!configured&&<p className="notice" role="alert">Falta configurar el servidor de evidencias. Contacta a administración antes de comenzar un rondín.</p>}
 {active&&<a className="guard-primary" href={"/guard/patrols/"+active}>Continuar rondín abierto</a>}
 {!options.length&&!active&&<p className="muted">No hay recorridos disponibles. Verifica que tu entrada esté confirmada, tu turno siga vigente y existan recorridos activos para tu puesto. <a href="/guard/shifts">Mis turnos</a></p>}
 {options.length>500&&<p className="notice">Se muestran hasta 500 recorridos del puesto.</p>}
 <div className="patrol-option-list">{options.slice(0,500).map(opt=><article key={opt.shift_id+":"+opt.route_id} className="patrol-option"><div><strong>{opt.route_name}</strong><p className="muted">{opt.site_name} · {opt.post_name} · {opt.total_points} puntos · Cada {opt.interval_minutes} min</p><small>Disponible desde {patrolTime(opt.due_at,opt.time_zone)} · Versión {opt.route_version}</small></div><button disabled={!sender.ready||!sender.online||sender.busy||!!sender.rows.length||sender.conflict||!!active||!opt.can_start||!configured} onClick={()=>void sender.send(base=>({...base,kind:"start",shiftId:opt.shift_id,routeId:opt.route_id,revisionId:opt.revision_id}))}>{sender.busy?"Procesando…":active?"Hay un rondín abierto":opt.can_start?"Iniciar rondín":"Aún no programado"}</button></article>)}</div>
 <a className="nav-link" href="/guard/patrols">Actualizar disponibilidad</a>
 </section>;
}
export function GuardReportActions(props:React.ComponentProps<typeof ReportActions>){
 const sender=useSender();
 return <ReportActions {...props} pendingLocal={!sender.ready||sender.rows.some(row=>row.item.runId===props.runId)}/>;
}
export function PatrolControls({run,evidence,organization,configured}:{run:RunDetail;evidence:EvidenceState;organization:string;configured:boolean}){
 const sender=useSender(),{next,missing,closing}=projectPatrol(run.steps,evidence.positions,sender.projectRows,run.run_id);
 const [qr,setQr]=useState(""),[reading,setReading]=useState(false),[scanError,setScanError]=useState(""),[confirm,setConfirm]=useState(false);
 const readBusy=useRef(false);
 useEffect(()=>{setQr("");setScanError("");},[next?.position]);
 async function read(file?:File){
  if(!file||readBusy.current||sender.busy||sender.locked||sender.conflict||closing||Date.now()>=Date.parse(run.shift_ends_at))return;
  readBusy.current=true;setReading(true);setQr("");setScanError("");
  try{
   const decoded=await decodePatrolImage(file,jsQR);
   if(!decoded||!parsePointQr(decoded))throw Error();
   setQr(decoded);
  }catch{setScanError("No se reconoció una etiqueta válida de punto. Vuelve a fotografiar el QR con buena iluminación.");}
  finally{readBusy.current=false;setReading(false);}
 }
 if(sender.locked)return <LockNotice/>;
 if(!run.can_operate&&!run.can_interrupt&&!sender.rows.length)return null;
 const disabled=!sender.ready||sender.busy||reading||sender.conflict||closing||sender.rows.some(row=>row.item.runId!==run.run_id);
 const expired=Date.now()>=Date.parse(run.shift_ends_at);const captureDisabled=disabled||expired;
 return <section className="card section-card patrol-control"><Connection sender={sender} runId={run.run_id}/>
 {closing&&<p className="notice">Cierre y PDF pendientes de confirmación. No se ha cerrado oficialmente hasta sincronizar.</p>}
 {run.can_operate&&missing&&!closing&&<EvidenceCapture key={missing.position} position={missing.position} pointName={missing.name} disabled={captureDisabled||!configured} save={(blob,redactions)=>Date.now()<Date.parse(run.shift_ends_at)?sender.savePhoto(run.run_id,missing.position,redactions,blob):Promise.resolve(false)}/>}
 {run.can_operate&&!closing&&next&&(!evidence.required||!missing)&&<><div className="patrol-next-title"><small>Siguiente punto · {next.position} de {run.total_points}</small><h2>{next.point_code} · {next.name}</h2><p>{next.instructions}</p></div>
 <p className="muted">Escanea el QR de este punto y registra su ubicación puntual. La imagen del QR se procesa localmente. Después de guardar la lectura se solicitará la fotografía de evidencia.</p>
 <div className="form"><label>Leer QR desde cámara o imagen<input type="file" accept="image/*" capture="environment" disabled={captureDisabled} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>{reading&&<p role="status">Leyendo etiqueta…</p>}{scanError&&<p role="alert" className="notice">{scanError}</p>}
 <label>Contenido leído / lector externo<input value={qr} onChange={e=>setQr(e.target.value)} maxLength={80} autoComplete="off" spellCheck={false} disabled={captureDisabled} placeholder="SV-POINT:v1:…"/></label>
 <button disabled={captureDisabled||!parsePointQr(qr)||!configured} onClick={()=>{if(Date.now()<Date.parse(run.shift_ends_at))void sender.send(async base=>({...base,kind:"visit",runId:run.run_id,position:next.position,qr,sample:await captureAttendanceLocation(navigator.geolocation)}));}}>{sender.busy?"Obteniendo GPS y guardando…":"Registrar punto con GPS"}</button></div>
 <p className="muted">Si el GPS no está disponible, se guardará la lectura con ubicación pendiente de revisión. El GPS de capturas diferidas no se considera verificado.</p></>}
 {run.can_operate&&!closing&&!next&&(!evidence.required||!missing)&&<div className="patrol-actions"><h2>Todos los puntos capturados</h2><p>{run.unverified_points?run.unverified_points+" puntos requieren revisión de GPS.":"Verifica el estado oficial después de sincronizar."}</p><button disabled={captureDisabled||!configured} onClick={()=>void sender.send(base=>({...base,kind:"finish",runId:run.run_id,complete:true}))}>Finalizar rondín</button></div>}
 {!run.can_operate&&run.status==="in_progress"&&<p className="notice">La asignación ya no está vigente. No puedes registrar más puntos.</p>}
 {run.can_interrupt&&!closing&&<details className="patrol-interrupt"><summary>{run.status==="incomplete"?"Confirmar cierre incompleto":"Interrumpir como incompleto"}</summary><div className="form"><p>Se conservarán los puntos registrados. No se marcará como completado.</p><label className="check-label"><input type="checkbox" checked={confirm} onChange={e=>setConfirm(e.target.checked)} disabled={disabled}/>Confirmo el cierre incompleto</label><button className="secondary" disabled={disabled||!confirm||(!sender.online&&expired)} onClick={()=>void sender.send(base=>({...base,kind:"finish",runId:run.run_id,complete:false}))}>Cerrar incompleto</button></div></details>}
 </section>;
}
