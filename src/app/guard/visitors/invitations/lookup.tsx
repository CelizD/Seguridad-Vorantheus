"use client";
import {useActionState,useEffect,useRef,useState} from "react";
import jsQR from "jsqr";
import {decodePatrolImage} from "../../../../patrol-scanner.mjs";
import {parseVisitorInvitation} from "../../../../visitor-invitations.mjs";
import {VISITOR_PURPOSES} from "../../../../visitors.mjs";
import {lookupInvitation,confirmArrival,type LookupState,type ArrivalState} from "./actions";
const arrivalInitial:ArrivalState={status:"idle"};
const initial:LookupState={status:"idle"};
const messages:Record<string,string>={missing:"Referencia no disponible para este puesto y ventana.",invalid:"Referencia inválida.",forbidden:"El turno, la instalación o los permisos ya no están disponibles.",failed:"No se pudo consultar. Vuelve a intentar."};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export function LookupCard({organization,shift}:{organization:string;shift:string}){
 const [accepted,setAccepted]=useState("");
 const [state,action,pending]=useActionState(lookupInvitation,initial),[reference,setReference]=useState(""),[reading,setReading]=useState(false),[scanError,setScanError]=useState(""),busy=useRef(false);
 useEffect(()=>{if(!pending&&state.status!=="found")setAccepted("");},[pending,state.status]);
 async function read(file?:File){
  if(!file||busy.current||pending)return;busy.current=true;setReading(true);setScanError("");setReference("");
  try{const decoded=await decodePatrolImage(file,jsQR);if(!parseVisitorInvitation(decoded))throw Error();setReference(decoded??"");}
  catch{setScanError("No se reconoció un QR válido de invitación.");}finally{busy.current=false;setReading(false);}
 }
 return <section className="card"><h2>Consultar invitación</h2><p>Lee el QR o captura la referencia. Esta consulta no registra ni autoriza el ingreso.</p>
 <label>Leer QR desde cámara o imagen<input type="file" accept="image/*" capture="environment" disabled={reading||pending} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>
 {reading&&<p role="status">Leyendo QR…</p>}{scanError&&<p role="alert">{scanError}</p>}
 <form action={f=>{setAccepted(reference);action(f);setReference("");}} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><label>Referencia<input name="reference" autoComplete="off" maxLength={90} spellCheck={false} value={reference} onChange={e=>setReference(e.target.value)} disabled={reading||pending} required/></label><button disabled={pending||reading||!parseVisitorInvitation(reference)}>{pending?"Consultando…":"Verificar referencia"}</button></form>
 {messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 {!pending&&state.status==="found"&&state.result&&state.request&&<article className="shift-card"><strong>Datos de la última consulta</strong><p>{state.result.visitor_name} · {VISITOR_PURPOSES[state.result.purpose]}</p><p>{format(state.result.starts_at,state.result.time_zone)} – {format(state.result.ends_at,state.result.time_zone)} · {state.result.time_zone}</p><p className="hint">No es una autorización de entrada. La vigencia se comprobará nuevamente.</p><ArrivalCard key={state.request} organization={organization} shift={shift} request={state.request} reference={accepted} clearReference={setAccepted}/></article>}</section>;
}

function ArrivalCard({organization,shift,request,reference,clearReference}:{organization:string;shift:string;request:string;reference:string;clearReference:(value:string)=>void}){
 const [state,action,pending]=useActionState(confirmArrival,arrivalInitial);
 const terminal=state.status==="saved"||state.status==="missing"||state.status==="forbidden"||state.status==="invalid";
 useEffect(()=>{if(terminal)clearReference("");},[terminal,clearReference]);
 const messages:Record<string,string>={saved:"Entrada registrada. Consulta la lista de visitantes presentes.",missing:"Esta referencia ya no está disponible o ya fue utilizada. Consulta el registro antes de continuar.",invalid:"La confirmación no es válida.",forbidden:"El turno o los permisos dejaron de estar disponibles.",failed:"No se pudo confirmar. Reintenta con esta misma solicitud o consulta el registro."};
 return <>{messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 {state.status==="saved"?<a href={"/guard/visitors?shift="+encodeURIComponent(shift)}>Ver visitantes presentes</a>:terminal||!reference?null:<form className="form" action={f=>{f.set("reference",reference);action(f);}}>
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={request}/>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo la presencia de la persona, verifiqué su identidad y autoricé su ingreso conforme al procedimiento del puesto.</label><button disabled={pending}>{pending?"Registrando…":"Confirmar llegada y entrada"}</button></form>}</>;
}
