"use client";
import {useActionState,useState} from "react";
import Link from "next/link";
import {validateFormAnswers,type FormField} from "../../../forms.mjs";
import {submitResponse,type CaptureState} from "./actions";
const initial:CaptureState={status:"idle"};
export function FormCapture({fields,organization,site,template,version,requestId}:{fields:FormField[];organization:string;site:string;template:string;version:string;requestId:string}){
 const [raw,setRaw]=useState<Record<string,string>>({}),[request]=useState(requestId),[state,action,pending]=useActionState(submitResponse,initial);
 const entries=fields.filter(f=>typeof raw[f.key]==="string"&&raw[f.key]!=="").map(f=>[f.key,f.type==="number"?Number(raw[f.key]):f.type==="boolean"?raw[f.key]==="true":raw[f.key]]);
 const answers=Object.fromEntries(entries),valid=validateFormAnswers(fields,answers);
 const change=(key:string,value:string)=>setRaw(old=>({...old,[key]:value}));
 const messages:Record<string,string>={invalid:"Las respuestas no cumplen la definición publicada.",forbidden:"Ya no tienes permiso para enviar este formulario.",conflict:"El identificador ya se utilizó con otra respuesta. No se creó un duplicado.",failed:"No se pudo confirmar el envío. Reintenta sin cambiar las respuestas.",selection:"Cambió la empresa seleccionada. Consulta la plantilla nuevamente."};
 if(state.status==="submitted")return <section className="card"><h2>Respuesta registrada</h2><p role="status">Folio: {state.responseId}</p><p>Fecha de recepción: {state.submittedAt}</p><Link className="nav-link" href={"/account/forms?site="+site}>Volver a plantillas</Link></section>;
 return <section className="card"><h2>Capturar respuesta</h2><p>El envío es definitivo y se vincula a esta versión publicada. Evita introducir secretos o datos no autorizados.</p>
 <form className="form" action={action}><input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/><input type="hidden" name="template" value={template}/><input type="hidden" name="version_id" value={version}/><input type="hidden" name="request_id" value={request}/><input type="hidden" name="answers" value={JSON.stringify(answers)}/>
 <fieldset disabled={pending} className="form">{fields.map(f=><label key={f.key}>{f.label}{f.required?" *":""}{f.type==="long_text"?<textarea required={f.required} value={raw[f.key]??""} maxLength={f.max??1000} onChange={e=>change(f.key,e.target.value)}/>:f.type==="select"||f.type==="boolean"?<select required={f.required} value={raw[f.key]??""} onChange={e=>change(f.key,e.target.value)}><option value="">Seleccionar</option>{f.type==="boolean"?<><option value="true">Sí</option><option value="false">No</option></>:(f.options??[]).map(o=><option key={o} value={o}>{o}</option>)}</select>:<input required={f.required} type={f.type==="number"?"number":f.type==="date"?"date":"text"} value={raw[f.key]??""} maxLength={f.type==="text"?f.max??120:undefined} min={f.type==="number"?f.min??-1e9:f.type==="date"?"1900-01-01":undefined} max={f.type==="number"?f.max??1e9:f.type==="date"?"2100-12-31":undefined} step={f.type==="number"?"any":undefined} onChange={e=>change(f.key,e.target.value)}/>}</label>)}<label><input type="checkbox" name="confirm" value="yes" required/> Confirmo enviar las respuestas de forma definitiva</label></fieldset>
 {!valid&&<p className="muted">Completa los campos obligatorios y respeta los límites.</p>}<button disabled={pending||!valid}>{pending?"Enviando…":"Enviar respuesta"}</button></form>
 {messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}</section>;
}
