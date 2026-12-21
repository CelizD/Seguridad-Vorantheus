import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {instructionPage} from "../../../instructions.mjs";
import {canHandlePanicDrill,validDrillStatus,DRILL_STATUSES,DRILL_OUTCOMES,DRILL_TARGETS,DRILL_REASONS,DRILL_REVIEWS} from "../../../panic-drills.mjs";
import {transitionDrill,followupDrill} from "./actions";
export const dynamic="force-dynamic";
type Site={id:string;name:string};
type Drill={drill_id:string;post_id:string;status:string;recorded_at:string;acknowledged_at:string|null;closed_at:string|null;outcome:string|null;can_manage:boolean;escalated_at:string|null;escalation_target:string|null;escalation_reason:string|null;reviewed_at:string|null;review_result:string|null;can_escalate:boolean;can_review:boolean;can_close:boolean};
const messages:Record<string,string>={invalid:"Revisa el estado y la confirmación de entrenamiento.",forbidden:"El módulo o tus permisos cambiaron.",changed:"El ejercicio cambió. Consulta el estado actualizado.",failed:"No se confirmó la operación. Consulta el estado antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string;state?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canHandlePanicDrill(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","panic_drills").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),page=Math.min(instructionPage(q.page),2001),filter=q.state&&validDrillStatus(q.state)?q.state:"all";
 let rows:Drill[]=[],posts:{id:string;name:string}[]=[];
 if(site){const [d,p]=await Promise.all([supabase.rpc("list_panic_drill_followups",{p_org:selected.id,p_site:site.id,p_status:filter,p_offset:(page-1)*50}),supabase.from("posts").select("id,name").eq("organization_id",selected.id).eq("site_id",site.id)]);
 if(d.error?.code==="42501")redirect("/account?status=forbidden");if(d.error||p.error)throw Error("Could not load drills");rows=d.data??[];posts=p.data??[];}
 const href=(n:number)=>"/account/panic-drills?"+new URLSearchParams({site:site?.id??"",state:filter,page:String(n)});
 return <AdminShell title="Gestión de simulacros" description={selected.name+" · Sólo entrenamiento. No envía alertas reales ni solicita ayuda."} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/panic-drills/reports"+(site?"?site="+site.id:"")}>Historial y métricas</Link></nav>
 <p className="notice">Un registro pendiente sólo acredita almacenamiento. El reconocimiento requiere una acción humana. Actualiza la consulta manualmente; no hay recepción en tiempo real.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required><option value="" disabled>Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={filter}>{Object.entries(DRILL_STATUSES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button className="secondary">Actualizar bandeja</button></form></section>
 {!rows.length?<p className="muted">No hay ejercicios en esta página.</p>:rows.slice(0,50).map(d=><article className="card" key={d.drill_id}><h2>{DRILL_STATUSES[d.status]??"Estado no disponible"} · {posts.find(p=>p.id===d.post_id)?.name??"Puesto"}</h2><p>Registrado: {new Date(d.recorded_at).toISOString()}</p>{d.acknowledged_at&&<p>Reconocimiento humano: {new Date(d.acknowledged_at).toISOString()}</p>}{d.closed_at&&<p>Cierre: {new Date(d.closed_at).toISOString()} · {DRILL_OUTCOMES[d.outcome??""]}</p>}<small>Simulacro · {d.drill_id}</small>
 {d.escalated_at&&<section><p>Escalamiento simulado: {DRILL_TARGETS[d.escalation_target??""]} · {DRILL_REASONS[d.escalation_reason??""]} · {new Date(d.escalated_at).toISOString()}</p>{d.reviewed_at?<p>Revisión: {DRILL_REVIEWS[d.review_result??""]} · {new Date(d.reviewed_at).toISOString()}</p>:<p className="notice">Revisión pendiente. No se permite cerrar hasta que otro responsable autorizado revise el ejercicio.</p>}</section>}
 {site&&(d.can_escalate||d.can_review)&&<form action={followupDrill} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="drill" value={d.drill_id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="filter" value={filter}/><input type="hidden" name="stage" value={d.can_escalate?"requested":"reviewed"}/>
 {d.can_escalate?<><label>Rol de revisión<select name="target" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(DRILL_TARGETS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label>Motivo<select name="detail" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(DRILL_REASONS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label></>:<><input type="hidden" name="target" value={d.escalation_target??""}/><label>Resultado de revisión<select name="detail" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(DRILL_REVIEWS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label></>}
 <label className="check-label"><input type="checkbox" name="confirm" value="simulation" required/>Confirmo esta acción de entrenamiento; no se envía ningún aviso externo.</label><button className="secondary">{d.can_escalate?"Escalar simulacro":"Registrar revisión"}</button></form>}
 {d.can_manage&&site&&(d.status==="pending"||d.can_close)&&<form action={transitionDrill} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="drill" value={d.drill_id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="filter" value={filter}/><input type="hidden" name="expected" value={d.status}/><input type="hidden" name="next" value={d.status==="pending"?"acknowledged":"closed"}/>
 {d.status==="acknowledged"&&<label>Resultado<select name="outcome" defaultValue="" required><option value="" disabled>Seleccionar</option>{Object.entries(DRILL_OUTCOMES).filter(([k])=>d.review_result!=="requires_followup"||k==="needs_review").map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>}
 <label className="check-label"><input type="checkbox" name="confirm" value="simulation" required/>{d.status==="pending"?"Confirmo que revisé este simulacro.":"Confirmo el cierre del ejercicio. No es una emergencia real."}</label><button className="secondary">{d.status==="pending"?"Reconocer simulacro":"Cerrar simulacro"}</button></form>}
 {!d.can_manage&&d.status!=="closed"&&<p className="muted">Requiere atención por otra persona autorizada.</p>}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de simulacros">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>50&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></AdminShell>;
}
