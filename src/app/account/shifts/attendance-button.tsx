"use client";
import { useRef,useState } from "react";
import { useRouter } from "next/navigation";
import { captureAttendanceLocation,LOCATION_STATUS,type GpsSample } from "../../../attendance.mjs";
import { markAttendance } from "./actions";
export function AttendanceButton({organization,actor,shift,kind,locationRequired}:{organization:string;actor:string;shift:string;kind:"in"|"out";locationRequired:boolean}){
 const router=useRouter(),requestId=useRef<string|null>(null),running=useRef(false);
 const [busy,setBusy]=useState(false),[fallback,setFallback]=useState(false),[message,setMessage]=useState(""),[confirmed,setConfirmed]=useState(false);
 async function submit(withLocation:boolean){
  if(running.current||confirmed)return;
  running.current=true;setBusy(true);setMessage("");
  try{
   if(!navigator.onLine){setMessage("Sin conexión. No se ha registrado una marca. Intenta en línea.");return;}
   let sample:GpsSample|null=null;
   if(withLocation){
    sample=await captureAttendanceLocation(navigator.geolocation);
    if(!sample){setFallback(true);setMessage("Permiso denegado, GPS no disponible o precisión inválida. Puedes intentar de nuevo o registrar sin ubicación para revisión.");return;}
   }
   requestId.current??=crypto.randomUUID();
   const result=await markAttendance({organization,actor,shift,kind,requestId:requestId.current,sample});
   if(result.ok){setConfirmed(true);setMessage("Marca confirmada · "+(LOCATION_STATUS[result.locationStatus]??result.locationStatus));router.refresh();}
   else {setMessage(result.reason==="forbidden"?"Sesión, empresa o asignación no autorizada.":result.reason==="conditions"?"No cumple las condiciones del turno. Actualiza la pantalla y revisa el horario u otro turno abierto.":"No se confirmó la marca. Reintenta para recuperar el recibo.");}
  }catch{setMessage("No se pudo confirmar. Repite la solicitud en línea; no se duplicará una marca ya guardada.");}
  finally{running.current=false;setBusy(false);}
 }
 return <div className="shift-mark">
  {locationRequired&&<p className="muted">Se solicita tu ubicación solo para esta marca; si no está disponible o queda fuera, se registrará para revisión.</p>}
  <button disabled={busy||confirmed} onClick={()=>void submit(locationRequired)}>{confirmed?"Marca confirmada":busy?"Procesando…":kind==="in"?"Marcar entrada":"Marcar salida"}</button>
  {fallback&&!confirmed&&<button className="secondary" disabled={busy} onClick={()=>void submit(false)}>Registrar sin ubicación</button>}
  {message&&<p className="notice" role="status">{message}</p>}
 </div>;
}
