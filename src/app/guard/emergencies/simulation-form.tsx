"use client";
import {useActionState,useState} from "react";
import {emergencyScenarioKinds,emergencyExerciseModes,emergencyDocumentationKinds,emergencyScenarioLabels,emergencyModeLabels,emergencyDocumentationLabels} from "../../../emergencies.mjs";
import type {EmergencyScenarioKind,EmergencyExerciseMode,EmergencyDocumentationKind} from "../../../emergencies.mjs";
import {recordSimulation,type SimulationState} from "./actions";
const initial:SimulationState={status:"idle"};
const messages:Record<string,string>={invalid:"Revisa los datos y la confirmación.",forbidden:"No tienes permiso para este turno.",unavailable:"El turno o referencia de coordinación no está habilitado.",conflict:"La solicitud ya se registró con otros datos.",failed:"No se confirmó el registro. Reintenta sin cambiar los datos ni recargar la página."};
export function SimulationForm({organization,shift,request,enabled}:{organization:string;shift:string;request:string;enabled:boolean}){
 const [state,action,pending]=useActionState(recordSimulation,initial);
 const [requestKey]=useState(request),[scenario,setScenario]=useState<EmergencyScenarioKind>("other"),[mode,setMode]=useState<EmergencyExerciseMode>("synthetic"),[doc,setDoc]=useState<EmergencyDocumentationKind>("none"),[confirmed,setConfirmed]=useState(false);
 const [wasEnabled]=useState(enabled);
 if(!wasEnabled&&!enabled)return <section className="card"><h2>Registro simulado no habilitado</h2><p>Este puesto no tiene una referencia de coordinación activa.</p></section>;
 return <section className="card"><h2>Registrar evento simulado</h2>
 {state.status==="saved"?<div role="status"><p>Simulación registrada. Identificador interno: <strong>{state.event}</strong>. No se envió ninguna alerta.</p><a className="guard-link" href={"/guard/emergencies?"+new URLSearchParams({shift})}>Consultar o registrar otra simulación</a></div>:<>
 {!enabled&&<p className="notice">La referencia está retirada. Sólo se puede reintentar una solicitud previamente registrada, sin modificar datos.</p>}
 <form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={requestKey}/>
 <label>Escenario<select name="scenario" value={scenario} onChange={e=>setScenario(e.target.value as EmergencyScenarioKind)} disabled={pending}>{emergencyScenarioKinds.map(v=><option key={v} value={v}>{emergencyScenarioLabels[v]}</option>)}</select></label>
 <label>Modalidad<select name="mode" value={mode} onChange={e=>setMode(e.target.value as EmergencyExerciseMode)} disabled={pending}>{emergencyExerciseModes.map(v=><option key={v} value={v}>{emergencyModeLabels[v]}</option>)}</select></label>
 <label>Documentación ficticia declarada<select name="documentation" value={doc} onChange={e=>setDoc(e.target.value as EmergencyDocumentationKind)} disabled={pending}>{emergencyDocumentationKinds.map(v=><option key={v} value={v}>{emergencyDocumentationLabels[v]}</option>)}</select></label>
 <p className="muted">El identificador interno es la única referencia documental. No se adjuntan archivos, datos de personas ni descripciones libres.</p>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" checked={confirmed} onChange={e=>setConfirmed(e.target.checked)} required disabled={pending}/>Confirmo que se trata exclusivamente de un escenario ficticio, no una emergencia real.</label>
 <button disabled={pending}>{pending?"Registrando…":enabled?"Registrar simulación":"Reintentar solicitud"}</button>
 </form></>}
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 </section>;
}
