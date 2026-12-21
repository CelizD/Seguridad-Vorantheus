"use client";
import {useEffect,useRef,useState} from "react";
import {makeScope} from "../../../guard-queue.mjs";
import {matchesInstructionReceipt} from "../../../instructions.mjs";
import {GUARD_SIGNAL_KEY,publishGuardContext} from "../../session-signal";
import type {OwnInstruction} from "../../account/instructions/types";
const time=(value:string)=>new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(value))+" UTC";
function ReadCard({row,enabled,confirm}:{row:OwnInstruction;enabled:boolean;confirm:(row:OwnInstruction)=>Promise<boolean>}){
 const [review,setReview]=useState(false),[busy,setBusy]=useState(false);const busyRef=useRef(false);
 async function submit(){
  if(!enabled||!review||busyRef.current||row.acknowledged_at)return;
  busyRef.current=true;setBusy(true);
  try{await confirm(row);}finally{busyRef.current=false;setBusy(false);}
 }
 return <article className="card instruction-card">
  <div className="instruction-tags"><span className={"state-pill "+(row.acknowledged_at?"positive":"warning")}>{row.acknowledged_at?"Lectura confirmada":"Pendiente de lectura"}</span>{row.priority==="urgent"&&<span className="state-pill warning">Prioritaria</span>}</div>
  <h2>{row.title}</h2><small>{row.site_name} · {row.post_name??"Toda la instalación"} · Versión {row.version}</small><small>Publicada {time(row.published_at)}</small>
  <div className="instruction-body">{row.body}</div>
  {row.acknowledged_at?<p className="instruction-confirmed">Confirmada {time(row.acknowledged_at)}</p>:<div className="form instruction-ack"><label className="check-label"><input type="checkbox" checked={review} onChange={e=>setReview(e.target.checked)} disabled={!enabled||busy}/>Leí esta versión y confirmo haber recibido las indicaciones.</label><button disabled={!enabled||!review||busy} onClick={()=>void submit()}>{busy?"Confirmando…":"Confirmar lectura"}</button></div>}
 </article>;
}
export function InstructionReader({organizationId,userId,rows,page,more}:{organizationId:string;userId:string;rows:OwnInstruction[];page:number;more:boolean}){
 const scope=makeScope(userId,organizationId),key=scope.key;
 const [ready,setReady]=useState(false),[online,setOnline]=useState(false),[locked,setLocked]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState(""),[current,setCurrent]=useState(rows),[stale,setStale]=useState(false),[reordered,setReordered]=useState(false);
 const active=useRef(false),lockedRef=useRef(false),busyRef=useRef(false),abort=useRef<AbortController|null>(null);
 useEffect(()=>{
  active.current=true;setOnline(navigator.onLine);setReady(true);
  function lock(){lockedRef.current=true;abort.current?.abort();setLocked(true);setCurrent([]);}
  function network(){setOnline(navigator.onLine);}
  function storage(e:StorageEvent){if(e.key===GUARD_SIGNAL_KEY&&e.newValue!==key)lock();}
  function page(e:PageTransitionEvent){if(e.persisted)lock();}
  let channel:BroadcastChannel|undefined;try{channel=new BroadcastChannel(GUARD_SIGNAL_KEY);channel.onmessage=e=>{if(e.data!==key)lock();};}catch{}
  window.addEventListener("storage",storage);window.addEventListener("online",network);window.addEventListener("offline",network);window.addEventListener("pageshow",page);publishGuardContext(key);
  const born=performance.now(),timer=window.setInterval(()=>{if(performance.now()-born>=24*60*60*1000)lock();},30000);
  return()=>{active.current=false;abort.current?.abort();channel?.close();window.clearInterval(timer);window.removeEventListener("storage",storage);window.removeEventListener("online",network);window.removeEventListener("offline",network);window.removeEventListener("pageshow",page);};
 },[key]);
 async function confirm(row:OwnInstruction){
  if(!ready||busyRef.current||lockedRef.current||!navigator.onLine||stale)return false;
  busyRef.current=true;setBusy(true);setMessage("");
  try{
   const p={organizationId:scope.organizationId,userId:scope.userId,instructionId:row.instruction_id,revisionId:row.revision_id};
   const controller=new AbortController();abort.current=controller;
   const response=await fetch("/api/guard/instructions",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(p),credentials:"same-origin",cache:"no-store",signal:AbortSignal.any([controller.signal,AbortSignal.timeout(15000)])});
   const data=await response.json();
   if(!active.current||lockedRef.current)return false;
   if(response.ok&&data.ok&&matchesInstructionReceipt(p,data.receipt)){
    setCurrent(previous=>previous.map(v=>v.revision_id===row.revision_id?{...v,acknowledged_at:data.receipt.acknowledged_at}:v));
    setMessage("Lectura confirmada. Puedes confirmar las demás de esta página; actualiza antes de pasar a otra.");setReordered(true);return true;
   }
   if(response.status===401||response.status===403){lockedRef.current=true;setLocked(true);setCurrent([]);}
   else if(response.status===409){setStale(true);setMessage("La consigna cambió o se archivó. Actualiza y lee la versión vigente.");}
   else setMessage("No se confirmó la lectura. Vuelve a intentarlo; el servidor no creará otra confirmación si ya existe.");
  }catch{if(active.current&&!lockedRef.current)setMessage("No llegó la confirmación. Recupera conexión y vuelve a intentarlo sin cambiar de versión.");}
  finally{busyRef.current=false;if(active.current&&!lockedRef.current)setBusy(false);}
  return false;
 }
 if(locked)return <section className="card"><h2>Verifica la sesión</h2><p className="muted">La empresa o sesión cambió. No se muestran consignas anteriores.</p><a className="guard-primary" href="/account">Verificar acceso</a></section>;
 return <>
 <section className="card instruction-card"><div className="split-title"><h2>Indicaciones vigentes</h2><span className={"state-pill "+(online?"positive":"warning")}>{online?"En línea":"Sin conexión"}</span></div>
 <p className="muted">{online?"Lee las consignas de tu instalación y puesto. Confirma cada versión por separado.":"Puedes consultar lo que ya está abierto, pero no confirmar lecturas ni comprobar si hay cambios hasta reconectar."}</p>
 <a className="nav-link" href="/guard/instructions">Actualizar consignas</a>
 {message&&<p role="status" className="notice">{message}</p>}
 </section>
 {!current.length&&<section className="card"><p>No hay consignas vigentes en esta página para tus asignaciones.</p></section>}
 {current.map(row=><ReadCard key={row.revision_id} row={row} enabled={ready&&online&&!busy&&!stale} confirm={confirm}/>)}
 {(!stale&&!reordered&&(page>1||more))&&<nav aria-label="Páginas de consignas" className="instruction-pagination">{page>1&&<a className="nav-link" href={"/guard/instructions?page="+(page-1)}>Anterior</a>}<span>Página {page}</span>{more&&page<5001&&<a className="nav-link" href={"/guard/instructions?page="+(page+1)}>Siguiente</a>}</nav>}
 </>;
}
