"use client";
import {useActionState,useState} from "react";
import {emergencyNextState} from "../../../../emergencies.mjs";
import {advanceSimulation,type CoordinationState} from "./actions";
const initial:CoordinationState={status:"idle"};
const messages:Record<string,string>={invalid:"Revisa la confirmación.",forbidden:"Permiso no disponible.",stale:"El estado cambió. Actualiza la consulta.",conflict:"Solicitud ya utilizada con datos diferentes.",failed:"No se confirmó el cambio. Reintenta sin recargar la página."};
export function CoordinationForm({organization,site,event,version,request}:{organization:string;site:string;event:string;version:0|1;request:string}){
 const [state,action,pending]=useActionState(advanceSimulation,initial),[key]=useState(request),[confirm,setConfirm]=useState(false);
 const next=emergencyNextState(version);
 if(!next)return null;
 return <form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/><input type="hidden" name="event" value={event}/><input type="hidden" name="request" value={key}/><input type="hidden" name="version" value={version}/><input type="hidden" name="state" value={next}/>
 {state.status==="saved"?<p role="status">Estado simulado actualizado.</p>:<><label className="check-label"><input type="checkbox" name="confirm" value="yes" checked={confirm} onChange={e=>setConfirm(e.target.checked)} disabled={pending} required/>Confirmo cambio exclusivamente administrativo y simulado.</label><button disabled={pending}>{pending?"Guardando…":next==="reviewed"?"Marcar revisado":"Cerrar simulación"}</button></>}
 {!pending&&messages[state.status]&&<p role="status">{messages[state.status]}</p>}
 </form>;
}
