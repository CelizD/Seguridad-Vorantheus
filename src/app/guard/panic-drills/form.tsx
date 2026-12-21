"use client";
import {useActionState} from "react";
import {recordDrill,type DrillState} from "./actions";
const initial:DrillState={status:"idle"};
const messages:Record<string,string>={invalid:"Confirma que únicamente es un ejercicio.",forbidden:"El módulo, turno o tus permisos ya no están disponibles.",unavailable:"El turno está cerrado o ya tiene un simulacro registrado.",failed:"No se confirmó el registro. Puedes reintentar este mismo ejercicio."};
export function DrillForm({organization,shift,request}:{organization:string;shift:string;request:string}){
 const [state,action,pending]=useActionState(recordDrill,initial);
 return <section className="card"><h2>Ejercicio de entrenamiento</h2>
 {state.status==="recorded"?<div role="status"><strong>Simulacro registrado</strong><p>No se envió ninguna alerta ni solicitud de ayuda.</p><small>Recibo: {state.id} · {state.at}</small></div>:<form action={action} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={request}/><label className="check-label"><input type="checkbox" name="confirm" value="simulation" required/>Confirmo que es únicamente un simulacro, no una emergencia.</label><button className="secondary" disabled={pending}>{pending?"Registrando ejercicio…":"Registrar simulacro"}</button></form>}
 {messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}</section>;
}
