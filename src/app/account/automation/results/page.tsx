import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageRules,validSimulationResult,REVIEW_DECISIONS} from "../../../../automation.mjs";
import type {SimulationResult} from "../../../../automation.mjs";
import {reviewResult} from "../actions";
export const dynamic="force-dynamic";
const labels={no_data:"Sin datos elegibles",not_matched:"Condición no cumplida",matched:"Condición cumplida"};
const notices:Record<string,string>={reviewed:"Decisión registrada. No se ejecutó ninguna acción.",conflict:"El resultado ya fue revisado o la solicitud entró en conflicto; consulta la decisión registrada.",invalid:"Revisa la solicitud y confirma la decisión.",failed:"No se confirmó la revisión. Consulta el estado antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;rule?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageRules(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(q.site)||!isUuid(q.rule))redirect("/account/automation?status=invalid");
 const site=q.site,rule=q.rule,after=isUuid(q.after)?q.after:null;
 const href=(cursor?:string)=>"/account/automation/results?"+new URLSearchParams({site,rule,...(cursor?{after:cursor}:{})});
 const d=await supabase.rpc("list_automation_results",{p_org:selected.id,p_site:site,p_rule:rule,p_after:after});
 if(d.error?.code==="42501")redirect("/account?status=forbidden");
 if(d.error?.code==="22023")redirect(href());
 if(d.error||!Array.isArray(d.data)||!d.data.every(validSimulationResult))throw Error("Could not load simulation results");
 const rows:SimulationResult[]=d.data;
 return <AdminShell title="Resultados simulados" description={selected.name+" · Revisión de evaluaciones"} email={user.email??""}>
 <p><Link href={"/account/automation?"+new URLSearchParams({site})} prefetch={false}>Volver a los borradores</Link></p>
 <p className="notice">Cada revisión es definitiva y sólo registra una decisión humana. No autoriza ejecución, alertas, tareas ni comunicados.</p>
 {typeof q.status==="string"&&Object.hasOwn(notices,q.status)&&<p role="status" className="notice">{notices[q.status]}</p>}
 {!rows.length?<p className="muted">No hay evaluaciones en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.run_id}>
 <h2>{labels[v.status]}</h2><p>{v.matched_count} de {v.examined_count} registros elegibles cumplen el umbral.</p><p>Evaluación: {v.evaluated_at}</p><p className="muted">Resultado: {v.run_id}</p>
 {v.decision?<><p><strong>{REVIEW_DECISIONS[v.decision]}</strong> · {v.reviewed_at}</p><p className="muted">Revisión: {v.review_id}</p></>:<form action={reviewResult} className="form">
 <p>Pendiente de revisión</p><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site}/><input type="hidden" name="rule" value={rule}/><input type="hidden" name="run" value={v.run_id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="after" value={after??""}/>
 <label>Decisión<select name="decision" required defaultValue=""><option value="" disabled>Seleccionar</option>{Object.entries(REVIEW_DECISIONS).map(([k,label])=><option key={k} value={k}>{label}</option>)}</select></label>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo registrar la decisión definitiva, sin efectos operativos.</label><button>Registrar revisión</button></form>}
 </article>)}
 <nav className="instruction-pagination" aria-label="Páginas de resultados">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].run_id)} prefetch={false}>Siguiente</Link>}</nav>
 </AdminShell>;
}
