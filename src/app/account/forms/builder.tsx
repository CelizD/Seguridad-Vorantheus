"use client";
import {useRef,useState} from "react";
import {FIELD_TYPES,validFormFields,validateFormAnswers,type FormField,type FieldType} from "../../../forms.mjs";
const labels:Record<FieldType,string>={text:"Texto corto",long_text:"Texto largo",number:"Número",boolean:"Sí/no",date:"Fecha",select:"Selección"};
type Row={id:number;key:string;label:string;type:FieldType;required:boolean;min:string;max:string;options:string};
const row=(id:number,f:FormField):Row=>({id,key:f.key,label:f.label,type:f.type,required:f.required,min:f.min===undefined?"":String(f.min),max:f.max===undefined?"":String(f.max),options:f.options?.join("\n")??""});
const empty=(id:number):Row=>({id,key:"",label:"",type:"text",required:false,min:"",max:"",options:""});
function serialize(rows:Row[]):FormField[]{return rows.map(r=>{
 const f:FormField={key:r.key.trim(),label:r.label.trim(),type:r.type,required:r.required};
 if(r.type==="select")f.options=r.options.split("\n").map(x=>x.trim()).filter(Boolean);
 if(["text","long_text","number"].includes(r.type)){if(r.min.trim())f.min=Number(r.min);if(r.max.trim())f.max=Number(r.max);}
 return f;
});}
export function FormPreview({fields}:{fields:FormField[]}){
 const [raw,setRaw]=useState<Record<string,string>>({}),[message,setMessage]=useState("");
 const change=(key:string,v:string)=>{setRaw(old=>({...old,[key]:v}));setMessage("");};
 function check(){
  const entries=fields.filter(f=>typeof raw[f.key]==="string"&&raw[f.key]!=="").map(f=>[f.key,f.type==="number"?Number(raw[f.key]):f.type==="boolean"?raw[f.key]==="true":raw[f.key]]);
  setMessage(validateFormAnswers(fields,Object.fromEntries(entries))?"Vista previa válida. No se guardó ninguna respuesta.":"Revisa los campos obligatorios, los tipos y los límites.");
 }
 return <section className="card"><h2>Vista previa</h2><p className="muted">Solo una prueba local. No captura respuestas reales.</p><div className="form">{fields.map(f=><label key={f.key}>{f.label}{f.required?" *":""}{f.type==="long_text"?<textarea value={raw[f.key]??""} maxLength={f.max??1000} onChange={e=>change(f.key,e.target.value)}/>:f.type==="select"||f.type==="boolean"?<select value={raw[f.key]??""} onChange={e=>change(f.key,e.target.value)}><option value="">Seleccionar</option>{f.type==="boolean"?<><option value="true">Sí</option><option value="false">No</option></>:(f.options??[]).map(o=><option key={o} value={o}>{o}</option>)}</select>:<input type={f.type==="number"?"number":f.type==="date"?"date":"text"} value={raw[f.key]??""} maxLength={f.type==="text"?f.max??120:undefined} min={f.type==="number"?f.min??-1e9:f.type==="date"?"1900-01-01":undefined} max={f.type==="number"?f.max??1e9:f.type==="date"?"2100-12-31":undefined} step={f.type==="number"?"any":undefined} onChange={e=>change(f.key,e.target.value)}/>}</label>)}</div><button className="secondary" type="button" onClick={check}>Comprobar respuestas</button>{message&&<p className="notice" role="status">{message}</p>}</section>;
}
export function FormBuilder({initialFields,initialName,organization,site,template,revision,action}:{initialFields:FormField[];initialName:string;organization:string;site:string;template?:string;revision?:number;action:(f:FormData)=>Promise<void>}){
 const [rows,setRows]=useState<Row[]>(()=>initialFields.length?initialFields.map((f,i)=>row(i,f)):[empty(0)]),next=useRef(Math.max(initialFields.length,1));
 const fields=serialize(rows),valid=validFormFields(fields);
 const change=(id:number,patch:Partial<Row>)=>setRows(old=>old.map(r=>r.id===id?{...r,...patch}:r));
 function move(i:number,delta:number){setRows(old=>{const j=i+delta;if(j<0||j>=old.length)return old;const copy=[...old];[copy[i],copy[j]]=[copy[j],copy[i]];return copy;});}
 return <><form className="form" action={action}><input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/>{template?<><input type="hidden" name="template" value={template}/><input type="hidden" name="revision" value={revision}/></>:<label>Código interno único<input name="code" required maxLength={32} pattern="[A-Za-z0-9\\-]+" placeholder="FORM-001"/></label>}<input type="hidden" name="fields" value={JSON.stringify(fields)}/><label>Nombre de la plantilla<input name="name" defaultValue={initialName} required maxLength={120}/></label>
 <div className="shift-grid">{rows.map((r,i)=><article className="shift-card" key={r.id}><strong>Campo {i+1}</strong><label>Clave del campo<input value={r.key} required maxLength={32} pattern="[a-z][a-z0-9_]{0,31}" placeholder="observacion" onChange={e=>change(r.id,{key:e.target.value})}/></label><label>Etiqueta<input value={r.label} required maxLength={100} onChange={e=>change(r.id,{label:e.target.value})}/></label><label>Tipo<select value={r.type} onChange={e=>change(r.id,{type:e.target.value as FieldType,min:"",max:"",options:""})}>{FIELD_TYPES.map(t=><option key={t} value={t}>{labels[t]}</option>)}</select></label><label><input type="checkbox" checked={r.required} onChange={e=>change(r.id,{required:e.target.checked})}/> Obligatorio</label>
 {["text","long_text","number"].includes(r.type)&&<><label>{r.type==="number"?"Valor mínimo":"Longitud mínima (opcional)"}<input type="number" step={r.type==="number"?"any":"1"} value={r.min} onChange={e=>change(r.id,{min:e.target.value})}/></label><label>{r.type==="number"?"Valor máximo":"Longitud máxima (opcional)"}<input type="number" step={r.type==="number"?"any":"1"} value={r.max} onChange={e=>change(r.id,{max:e.target.value})}/></label></>}
 {r.type==="select"&&<label>Opciones (una por línea, 2–20)<textarea value={r.options} onChange={e=>change(r.id,{options:e.target.value})}/></label>}
 <div className="section-nav"><button type="button" className="secondary" disabled={i===0} onClick={()=>move(i,-1)}>Subir</button><button type="button" className="secondary" disabled={i===rows.length-1} onClick={()=>move(i,1)}>Bajar</button><button type="button" className="secondary" disabled={rows.length===1} onClick={()=>setRows(old=>old.filter(x=>x.id!==r.id))}>Quitar</button></div></article>)}</div>
 <button type="button" className="secondary" disabled={rows.length>=20} onClick={()=>setRows(old=>[...old,empty(next.current++)])}>Agregar campo</button>{!valid&&<p className="muted">Completa claves únicas, etiquetas, opciones y límites válidos.</p>}<button disabled={!valid}>Guardar borrador</button></form>{valid&&<FormPreview key={JSON.stringify(fields)} fields={fields}/>}</>;
}
