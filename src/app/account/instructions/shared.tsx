import Link from "next/link";
import { randomUUID } from "node:crypto";
import {publishInstruction} from "./actions";
import type {InstructionDetail} from "./types";
import {MAX_INSTRUCTION_TITLE,MAX_INSTRUCTION_BODY} from "../../../instructions.mjs";
export const instructionMessages:Record<string,string>={saved:"Consigna publicada. Se requiere una nueva confirmación de lectura.",archived:"Consigna archivada; las versiones y recibos anteriores se conservaron.",stale:"La versión o estado cambió. Revisa la consigna actual antes de volver a enviar.",invalid:"Revisa los campos, el alcance y la confirmación.",duplicate:"Identificador ya utilizado. Actualiza e inténtalo de nuevo.",failed:"No se pudo completar la operación. Comprueba permisos y conexión.",selection:"Cambió la empresa seleccionada. Verifica tu espacio de trabajo."};
export function instructionTime(value:string){return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"short",timeZone:"UTC"}).format(new Date(value))+" UTC";}
export function InstructionPriority({priority}:{priority:string}){return <span className={"state-pill "+(priority==="urgent"?"warning":"neutral")}>{priority==="urgent"?"Prioritaria":"Normal"}</span>;}
export function InstructionStatus({status}:{status:unknown}){return typeof status==="string"&&Object.hasOwn(instructionMessages,status)?<p className="notice" role="status">{instructionMessages[status]}</p>:null;}
export function PageLinks({page,more,url,label}:{page:number;more:boolean;url:(page:number)=>string;label:string}){
 return (page>1||more)?<nav aria-label={label} className="instruction-pagination">{page>1&&<Link className="nav-link" href={url(page-1)} prefetch={false}>Anterior</Link>}<span>Página {page}</span>{more&&page<5001&&<Link className="nav-link" href={url(page+1)} prefetch={false}>Siguiente</Link>}</nav>:null;
}
export function InstructionEditor({organization,site,posts,detail}:{organization:string;site:string;posts:{id:string;name:string}[];detail?:InstructionDetail}){
 return <form action={publishInstruction} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="site" value={site}/><input type="hidden" name="request" value={randomUUID()}/>
 {detail?<><input type="hidden" name="instruction" value={detail.instruction_id}/><input type="hidden" name="expected" value={detail.current_revision_id}/><input type="hidden" name="expected_active" value={String(detail.active)}/><input type="hidden" name="post" value={detail.post_id??""}/><p className="muted">Alcance fijo: {detail.post_name??"Toda la instalación"}. La versión anterior quedará en el historial.</p></>:<label>Aplicar a<select name="post" defaultValue=""><option value="">Toda la instalación</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label>}
 <label>Título<input name="title" required maxLength={MAX_INSTRUCTION_TITLE} defaultValue={detail?.title??""} placeholder="Ej. Indicaciones de acceso a recepción"/></label>
 <label>Prioridad<select name="priority" defaultValue={detail?.priority??"normal"}><option value="normal">Normal</option><option value="urgent">Prioritaria</option></select></label>
 <label>Instrucciones<textarea name="body" required maxLength={MAX_INSTRUCTION_BODY} rows={7} defaultValue={detail?.body??""} placeholder="Describe las indicaciones que debe conocer el personal asignado."/></label>
 <p className="hint">No incluyas contraseñas, códigos de acceso, documentos personales ni datos de visitantes.</p>
 <label className="check-label"><input name="confirm" type="checkbox" value="yes" required/>Confirmo la publicación para todo el personal asignado al alcance seleccionado.</label>
 <button>{detail?(detail.active?"Publicar nueva versión":"Reactivar con nueva versión"):"Publicar consigna"}</button>
 </form>;
}
