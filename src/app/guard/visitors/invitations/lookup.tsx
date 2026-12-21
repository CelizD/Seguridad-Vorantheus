"use client";
import {useActionState,useRef,useState} from "react";
import jsQR from "jsqr";
import {decodePatrolImage} from "../../../../patrol-scanner.mjs";
import {parseVisitorInvitation} from "../../../../visitor-invitations.mjs";
import {VISITOR_PURPOSES} from "../../../../visitors.mjs";
import {lookupInvitation,type LookupState} from "./actions";
const initial:LookupState={status:"idle"};
const messages:Record<string,string>={missing:"Referencia no disponible para este puesto y ventana.",invalid:"Referencia inválida.",forbidden:"El turno, la instalación o los permisos ya no están disponibles.",failed:"No se pudo consultar. Vuelve a intentar."};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export function LookupCard({organization,shift}:{organization:string;shift:string}){
 const [state,action,pending]=useActionState(lookupInvitation,initial),[reference,setReference]=useState(""),[reading,setReading]=useState(false),[scanError,setScanError]=useState(""),busy=useRef(false);
 async function read(file?:File){
  if(!file||busy.current||pending)return;busy.current=true;setReading(true);setScanError("");setReference("");
  try{const decoded=await decodePatrolImage(file,jsQR);if(!parseVisitorInvitation(decoded))throw Error();setReference(decoded??"");}
  catch{setScanError("No se reconoció un QR válido de invitación.");}finally{busy.current=false;setReading(false);}
 }
 return <section className="card"><h2>Consultar invitación</h2><p>Lee el QR o captura la referencia. Esta consulta no registra ni autoriza el ingreso.</p>
 <label>Leer QR desde cámara o imagen<input type="file" accept="image/*" capture="environment" disabled={reading||pending} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>
 {reading&&<p role="status">Leyendo QR…</p>}{scanError&&<p role="alert">{scanError}</p>}
 <form action={f=>{action(f);setReference("");}} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><label>Referencia<input name="reference" autoComplete="off" maxLength={90} spellCheck={false} value={reference} onChange={e=>setReference(e.target.value)} disabled={reading||pending} required/></label><button disabled={pending||reading||!parseVisitorInvitation(reference)}>{pending?"Consultando…":"Verificar referencia"}</button></form>
 {messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 {state.status==="found"&&state.result&&<article className="shift-card"><strong>Última consulta: referencia vigente</strong><p>{state.result.visitor_name} · {VISITOR_PURPOSES[state.result.purpose]}</p><p>{format(state.result.starts_at,state.result.time_zone)} – {format(state.result.ends_at,state.result.time_zone)} · {state.result.time_zone}</p><p className="hint">No es una autorización de entrada. La vigencia puede cambiar.</p></article>}</section>;
}
