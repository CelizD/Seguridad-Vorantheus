"use client";
import {useActionState,useEffect,useRef,useState} from "react";
import QRCode from "qrcode";
import {encodeVisitorInvitation} from "../../../../../visitor-invitations.mjs";
import {issueInvitation,type IssueState} from "./actions";
const initial:IssueState={status:"idle"};
const messages:Record<string,string>={replayed:"La invitación ya fue emitida. Por seguridad no se puede recuperar la referencia; revócala y emite otra si no la conservaste.",invalid:"Solicitud inválida.",forbidden:"No tienes permiso.",unavailable:"Ya existe una invitación vigente, venció la visita o se alcanzó el límite.",failed:"No se pudo confirmar. Reintenta sin recargar esta pantalla o consulta el historial.",conflict:"El identificador se utilizó para otra visita."};
export function IssueCard({organization,site,preregistration,request,allowed}:{organization:string;site:string;preregistration:string;request:string;allowed:boolean}){
 const [state,action,pending]=useActionState(issueInvitation,initial),[copied,setCopied]=useState(false),[requestId]=useState(request),canvas=useRef<HTMLCanvasElement>(null);
 const code=encodeVisitorInvitation(state.reference),[qrError,setQrError]=useState(false);
 useEffect(()=>{if(code&&canvas.current)void QRCode.toCanvas(canvas.current,code,{width:240,margin:3,errorCorrectionLevel:"M"}).catch(()=>setQrError(true));},[code]);
 if(code)return <section className="card"><h2>Invitación emitida</h2><p>Comparte esta referencia únicamente con la persona prevista. No se puede volver a consultar el código en el sistema.</p><canvas ref={canvas} aria-label="Código QR de invitación"/>{qrError&&<p>Utiliza la referencia escrita.</p>}<label>Referencia<input readOnly value={code} onFocus={e=>e.currentTarget.select()}/></label><button type="button" onClick={()=>void navigator.clipboard?.writeText(code).then(()=>setCopied(true)).catch(()=>setCopied(false))}>{copied?"Copiada":"Copiar referencia"}</button><p className="hint">La invitación no autoriza el ingreso. Al salir de esta pantalla no podrás recuperar el código.</p></section>;
 return <section className="card"><h2>Emitir invitación</h2>{allowed?<form action={action} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/><input type="hidden" name="preregistration" value={preregistration}/><input type="hidden" name="request" value={requestId}/><button disabled={pending}>{pending?"Emitiendo…":"Generar referencia y QR"}</button></form>:<p>La emisión no está disponible. Revoca la invitación vigente si necesitas reemplazarla.</p>}{messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}</section>;
}
