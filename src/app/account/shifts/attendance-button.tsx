"use client";
import { useRef,useState } from "react";
import { captureAttendanceLocation,type GpsSample } from "../../../attendance.mjs";
import { SYNC_LABELS,SYNC_REASON_LABELS } from "../../../attendance-queue.mjs";
import { useAttendanceQueue } from "./attendance-provider";
type Props={shift:string;startsAt:string;endsAt:string;locationRequired:boolean;confirmedIn:boolean;confirmedOut:boolean;available:boolean;cancelled:boolean};
export function AttendanceControls(p:Props){
 const {ready,busy,online,now,rows,marks,enqueue}=useAttendanceQueue();
 const running=useRef(false),[capturing,setCapturing]=useState(false),[fallback,setFallback]=useState<"in"|"out"|null>(null),[message,setMessage]=useState("");
 const localIn=rows.some(r=>r.shiftId===p.shift&&r.kind==="in"),localOut=rows.some(r=>r.shiftId===p.shift&&r.kind==="out");
 const relevant=marks.filter(r=>r.shiftId===p.shift);
 const latest=(kind:"in"|"out")=>relevant.filter(r=>r.kind===kind).sort((a,b)=>b.capturedAt.localeCompare(a.capturedAt))[0];
 const entry=latest("in"),exit=latest("out"),officialIn=p.confirmedIn||relevant.some(r=>r.kind==="in"&&r.status==="confirmed"),officialOut=p.confirmedOut||relevant.some(r=>r.kind==="out"&&r.status==="confirmed");
 const pendingIn=localIn||relevant.some(r=>r.kind==="in"&&r.status==="pending_review"),pendingOut=localOut||relevant.some(r=>r.kind==="out"&&r.status==="pending_review");
 const provisionalIn=pendingIn||Boolean(entry?.status==="conflict");
 const allowIn=!p.cancelled&&!officialIn&&!pendingIn&&!officialOut&&p.available&&now>=Date.parse(p.startsAt)-3600000&&now<Date.parse(p.endsAt);
 const allowOut=!p.cancelled&&!officialOut&&!pendingOut&&(officialIn||provisionalIn);
 const inFlight=busy||capturing||!ready;
 async function capture(kind:"in"|"out",withLocation:boolean){
  if(inFlight||running.current)return;
  running.current=true;setCapturing(true);setMessage("");
  try{
   // Only an immediate online send carries transient GPS; offline storage never retains it.
   const live=navigator.onLine&&(kind==="in"||officialIn);
   let sample:GpsSample|null=null;
   if(live&&withLocation){sample=await captureAttendanceLocation(navigator.geolocation);if(!sample&&navigator.onLine){setFallback(kind);setMessage("GPS no disponible. Reintenta o guarda sin ubicación para revisión.");return;}}
   const stored=await enqueue(p.shift,kind,sample,live&&navigator.onLine);
   if(stored){setFallback(null);setMessage("Captura guardada localmente; consulta su recibo y estado.");}
   else setMessage("No se confirmó el guardado. Intenta nuevamente.");
  }finally{running.current=false;setCapturing(false);}
 }
 return <div className="shift-mark">
  {localIn&&<p className="shift-review">Entrada pendiente de entrega.</p>}{localOut&&<p className="shift-review">Salida pendiente de entrega.</p>}
  {([entry,exit].filter(Boolean)).map(r=>r&&<div key={r.id}><span className={"state-pill "+(r.status==="confirmed"?"positive":"warning")}>{r.kind==="in"?"Entrada":"Salida"} · {SYNC_LABELS[r.status]}</span><small className="shift-review"> {SYNC_REASON_LABELS[r.reason]??r.reason}</small></div>)}
  {(allowIn||allowOut)&&<p className="muted">{online?(p.locationRequired?"GPS puntual si el envío es inmediato; nunca se conserva en la cola.":"La marca se guarda primero localmente y luego se envía."):"La hora del dispositivo se guardará como evidencia pendiente. Sin GPS exacto guardado ni confirmación oficial."}</p>}
  {allowIn&&<button disabled={inFlight} onClick={()=>void capture("in",p.locationRequired)}>{capturing?"Procesando…":"Marcar entrada"}</button>}
  {allowOut&&<button disabled={inFlight} onClick={()=>void capture("out",p.locationRequired)}>{capturing?"Procesando…":"Marcar salida"}</button>}
  {fallback&&((fallback==="in"&&allowIn)||(fallback==="out"&&allowOut))&&<button className="secondary" disabled={inFlight} onClick={()=>void capture(fallback,false)}>Registrar sin ubicación</button>}
  {message&&<p role="status" className="notice">{message}</p>}
 </div>;
}
