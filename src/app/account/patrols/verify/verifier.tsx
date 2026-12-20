"use client";
import {useActionState,useState} from "react";
import {verifyPoint,type CheckResult} from "../actions";
import {parsePointQr} from "../../../../patrol.mjs";
const labels:Record<string,string>={valid:"Etiqueta vigente",revoked:"Etiqueta revocada; sustitúyela",invalid:"Código inválido, desconocido o fuera de tu ámbito",failed:"No se pudo comprobar",forbidden:"Empresa o permiso no disponible"};
export function PointVerifier({organization}:{organization:string}){
 const [state,submit,pending]=useActionState(verifyPoint,{status:""} as CheckResult),[code,setCode]=useState(""),[scanError,setScanError]=useState(""),[reading,setReading]=useState(false),[submitted,setSubmitted]=useState(false);
 async function readImage(file?:File){
  if(!file)return;setReading(true);setScanError("");setCode("");setSubmitted(false);let bitmap:ImageBitmap|undefined;
  try{
   if(!file.type.startsWith("image/")||file.size>10*1024*1024)throw Error();
   bitmap=await createImageBitmap(file,{resizeWidth:1600,resizeQuality:"high"});if(bitmap.height>3200)throw Error();
   const canvas=document.createElement("canvas");canvas.width=bitmap.width;canvas.height=bitmap.height;
   const ctx=canvas.getContext("2d",{willReadFrequently:true});if(!ctx)throw Error();
   ctx.drawImage(bitmap,0,0);const data=ctx.getImageData(0,0,canvas.width,canvas.height);
   const {default:jsQR}=await import("jsqr"),decoded=jsQR(data.data,data.width,data.height);
   if(!decoded||!parsePointQr(decoded.data))throw Error();setCode(decoded.data);
  }catch{setScanError("No se reconoció una etiqueta de punto. Intenta otra foto.");}
  finally{bitmap?.close();setReading(false);}
 }
 return <section className="card verifier-card"><h2>Verificar el QR impreso</h2><p className="muted">La imagen se analiza en el dispositivo; solo se consulta el identificador. Esta verificación no registra un rondín.</p>
  <form action={submit} onSubmit={()=>setSubmitted(true)} className="form"><input type="hidden" name="organization" value={organization}/>
   <label>Capturar o elegir imagen<input type="file" accept="image/*" capture="environment" disabled={reading||pending} onChange={e=>{void readImage(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>
   {scanError&&<p role="alert" className="notice">{scanError}</p>}
   <label>Código QR<input name="code" value={code} onChange={e=>{setCode(e.target.value);setSubmitted(false);}} required maxLength={80} disabled={pending||reading} autoComplete="off" spellCheck={false}/></label>
   <button disabled={!code||pending||reading}>{reading?"Leyendo…":pending?"Verificando…":"Comprobar"}</button>
  </form>
  {submitted&&state.status&&!pending&&<div className="notice" role="status"><strong>{labels[state.status]??"Sin resultado"}</strong>{state.name&&<p>{state.pointCode} · {state.name} · {state.site}</p>}</div>}
 </section>;
}
