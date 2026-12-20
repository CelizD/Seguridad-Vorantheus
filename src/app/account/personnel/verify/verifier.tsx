"use client";
import { useActionState,useState } from "react";
import { verifyCard,type Verification } from "../actions";
import { parseCredential } from "../../../../personnel.mjs";
import { roleLabels } from "../../../../lib/labels";
const labels:Record<string,string>={valid:"Credencial vigente",invalid:"Credencial desconocida o fuera de tu ámbito",revoked:"Credencial revocada",expired:"Credencial vencida",inactive:"Personal inactivo",failed:"No se pudo verificar. Intenta nuevamente en línea.",forbidden:"No tienes acceso o la empresa cambió."};
export function Verifier({organization}:{organization:string}){
  const [state,submit,pending]=useActionState(verifyCard,{status:""} as Verification);
  const [code,setCode]=useState(""),[scanError,setScanError]=useState(""),[reading,setReading]=useState(false),[submitted,setSubmitted]=useState(false);
  async function readImage(file:File|undefined){
    if(!file)return;
    setReading(true);setScanError("");setCode("");setSubmitted(false);
    let bitmap:ImageBitmap|undefined;
    try{
      if(!file.type.startsWith("image/")||file.size>10*1024*1024)throw new Error();
      bitmap=await createImageBitmap(file,{resizeWidth:1600,resizeQuality:"high"});
      if(bitmap.height>3200)throw new Error();
      const canvas=document.createElement("canvas");canvas.width=bitmap.width;canvas.height=bitmap.height;
      const ctx=canvas.getContext("2d",{willReadFrequently:true});if(!ctx)throw new Error();
      ctx.drawImage(bitmap,0,0);const data=ctx.getImageData(0,0,canvas.width,canvas.height);
      const {default:jsQR}=await import("jsqr");const result=jsQR(data.data,data.width,data.height);
      if(!result||!parseCredential(result.data))throw new Error();
      setCode(result.data);
    }catch{setScanError("No se reconoció un QR de credencial. Intenta otra foto o introduce el código.");}
    finally{bitmap?.close();setReading(false);}
  }
  return <section className="card verifier-card"><h2>Escanear o introducir código</h2>
    <p className="muted">La imagen se analiza únicamente en el dispositivo. Solo se envía el identificador a verificar.</p>
    <form action={submit} onSubmit={()=>setSubmitted(true)} className="form"><input type="hidden" name="organization" value={organization}/>
      <label>Capturar QR<input type="file" accept="image/*" capture="environment" onChange={e=>{void readImage(e.currentTarget.files?.[0]);e.currentTarget.value="";}} disabled={reading||pending}/></label>
      {scanError&&<p className="notice" role="alert">{scanError}</p>}
      <label>Código de credencial<input name="code" required value={code} maxLength={80} onChange={e=>{setSubmitted(false);setCode(e.target.value);}} disabled={pending||reading} autoComplete="off" spellCheck={false}/></label>
      <button disabled={reading||pending||!code}>{reading?"Leyendo QR…":pending?"Verificando…":"Verificar en línea"}</button>
    </form>
    {state.status&&submitted&&!pending&&<div role="status" className="notice"><strong>{labels[state.status]??"Credencial no disponible"}</strong>{state.status==="valid"&&<p>{state.name} · {state.number} · {roleLabels[state.role??""]}</p>}</div>}
  </section>;
}
