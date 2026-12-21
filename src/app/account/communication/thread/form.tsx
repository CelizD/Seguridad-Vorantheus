"use client";
import {useActionState,useState} from "react";
import {postMessage,type MessageState} from "./actions";
const initial:MessageState={status:"idle"};
const messages:Record<string,string>={invalid:"Escribe un mensaje válido de hasta 1000 caracteres.",forbidden:"El canal o tus permisos ya no están disponibles.",conflict:"Esta solicitud ya se usó para otro mensaje. Consulta el canal antes de enviar de nuevo.",failed:"No se confirmó el almacenamiento. Puedes reintentar exactamente el mismo mensaje."};
export function MessageForm({organization,site,channel,request,refreshHref}:{organization:string;site:string;channel:string;request:string;refreshHref:string}){
 const [state,action,pending]=useActionState(postMessage,initial);
 const [body,setBody]=useState("");
 const [requestId]=useState(request);
 const unavailable=state.status==="forbidden"||state.status==="conflict";
 return <section className="card"><h2>Nuevo mensaje</h2>
 {state.status==="stored"?<div role="status"><strong>Mensaje almacenado</strong><p>Este recibo no confirma entrega. Consulta las confirmaciones de lectura en el hilo.</p><small>{state.id} · {state.at}</small><p><a href={refreshHref}>Actualizar y escribir otro mensaje</a></p></div>:<form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/><input type="hidden" name="channel" value={channel}/><input type="hidden" name="request" value={requestId}/>
 <label>Mensaje<textarea name="body" rows={4} required maxLength={1000} value={body} onChange={e=>setBody(e.target.value)} readOnly={pending||state.status==="failed"||unavailable}/></label>
 <p className="muted">Sólo texto. No incluyas contraseñas, datos personales sensibles ni peticiones de emergencia.</p>
 <button disabled={pending||unavailable}>{pending?"Registrando…":state.status==="failed"?"Reintentar mensaje":"Enviar mensaje"}</button></form>}
 {messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}</section>;
}
