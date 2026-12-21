"use client";
import {useActionState,useState} from "react";
import {evaluateRule} from "./actions";
import type {EvaluationState} from "../../../automation.mjs";
const labels={no_data:"Sin datos elegibles",not_matched:"Condición no cumplida",matched:"Condición cumplida"};
export function EvaluationForm({org,site,rule,initialRequest}:{org:string;site:string;rule:string;initialRequest:string}){
 const [request,setRequest]=useState(initialRequest);
 return <RequestForm key={request} org={org} site={site} rule={rule} request={request} onNew={()=>setRequest(crypto.randomUUID())}/>;
}
function RequestForm({org,site,rule,request,onNew}:{org:string;site:string;rule:string;request:string;onNew:()=>void}){
 const [state,action,pending]=useActionState<EvaluationState,FormData>(evaluateRule,{});
 const result=state.receipt;
 return <div>
 <form action={action} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="rule" value={rule}/><input type="hidden" name="request" value={request}/>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo evaluar sin efectos operativos.</label><button disabled={pending}>{pending?"Evaluando…":"Simular condición"}</button>
 {result&&<button type="button" className="secondary" disabled={pending} onClick={onNew}>Preparar nueva evaluación</button>}</form>
 {state.error&&<p role="alert" className="notice">{state.error}</p>}
 {result&&<div role="status" className="notice"><strong>{labels[result.status]}</strong><p>{result.matched_count} de {result.examined_count} registros elegibles cumplen el umbral.</p><p>Evaluación: {result.evaluated_at} · {result.run_id}</p><p>Simulación sin efectos. No se ejecutó ninguna acción.</p></div>}
 </div>;
}
