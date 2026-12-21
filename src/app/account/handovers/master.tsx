"use client";
import {useRef,useState} from "react";
import {useRouter} from "next/navigation";
import {validMasterMeta,type MasterMeta} from "../../../handover-master-meta.mjs";
export function MasterReportActions({organization,actor,handover,ready,report,configured}:{organization:string;actor:string;handover:string;ready:boolean;report:MasterMeta|null;configured:boolean}){
 const router=useRouter(),flight=useRef(false),[current,setCurrent]=useState(report),[review,setReview]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState("");
 async function generate(){
  if(!configured||!ready||!review||current||flight.current||!navigator.onLine)return;
  flight.current=true;setBusy(true);setMessage("");
  try{
   const response=await fetch("/api/guard/handover-master",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({organizationId:organization,handoverId:handover,reviewed:true}),credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
   const data=await response.json();
   if(!response.ok||!data.ok||data.report?.userId!==actor||data.report?.organizationId!==organization||!validMasterMeta(data.report,handover))throw Error("Unconfirmed");
   setCurrent(data.report);router.refresh();
  }catch{setMessage("No se confirmó el informe. Revisa el turno y sus rondines, actualiza el estado y reintenta.");}
  finally{flight.current=false;setBusy(false);}
 }
 return <section className="evidence-capture"><h2>Informe maestro</h2>{current?<><p>PDF confirmado · {(current.size_bytes/1000000).toFixed(2)} MB</p><small className="report-digest">SHA-256: {current.sha256}</small>{configured&&<a className="guard-primary" href={"/api/guard/handover-master?"+new URLSearchParams({org:organization,handover})} download>Descargar PDF maestro</a>}<p className="muted">Las fotos y trazos temporales se consolidaron en este PDF privado.</p></>:<><p className="muted">{ready?"Los requisitos del servidor están confirmados.":"Requiere salida confirmada, recepción, ambas fotos y firmas, resolver asistencia pendiente y generar los PDF de rondines."}</p>{!configured&&<p className="notice">La clave de evidencias aún no está configurada.</p>}{ready&&<><label className="check-label"><input type="checkbox" checked={review} disabled={busy} onChange={e=>setReview(e.target.checked)}/>Confirmo que revisé la operación y no quedan capturas locales por sincronizar.</label><button type="button" disabled={!configured||!review||busy} onClick={()=>void generate()}>{busy?"Generando informe…":"Generar PDF maestro"}</button></>}</>}{message&&<p role="status" className="notice">{message}</p>}</section>;
}
