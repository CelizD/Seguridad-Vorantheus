import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageRules,validHistoryRange,validHistoryEvent,validAutomationHistory,AUTOMATION_EVENTS,REVIEW_DECISIONS} from "../../../../automation.mjs";
export const dynamic="force-dynamic";
const labels={no_data:"Sin datos elegibles",not_matched:"Condición no cumplida",matched:"Condición cumplida"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;through?:string;event?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageRules(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(q.site))redirect("/account/automation?status=invalid");
 const site=q.site,now=new Date(),today=now.toISOString().slice(0,10),week=new Date(now.getTime()-6*86400000).toISOString().slice(0,10);
 const from=q.from??week,through=q.through??today,event=q.event??"";
 if(!validHistoryRange(from,through)||!validHistoryEvent(event))redirect("/account/automation/history?"+new URLSearchParams({site,status:"invalid"}));
 const after=isUuid(q.after)?q.after:null;
 const href=(cursor?:string)=>"/account/automation/history?"+new URLSearchParams({site,from,through,event,...(cursor?{after:cursor}:{})});
 const r=await supabase.rpc("automation_history",{p_org:selected.id,p_site:site,p_from:from,p_through:through,p_event:event||null,p_after:after});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");
 if(r.error?.code==="22023"&&after)redirect(href());
 if(r.error||!validAutomationHistory(r.data))throw Error("Could not load automation history");
 const {summary:s,rows}=r.data;
 return <AdminShell title="Historial de simulaciones" description={selected.name+" · Métricas por instalación"} email={user.email??""}>
 <p><Link href={"/account/automation?"+new URLSearchParams({site})} prefetch={false}>Volver a los borradores</Link></p>
 <p className="notice">Sólo simulaciones, incluidas las reglas archivadas, de módulos de origen habilitados. Sin identidades ni datos originales. Las métricas cuentan evaluaciones, no personas ni eventos operativos únicos.</p>
 {q.status==="invalid"&&<p role="alert" className="notice">Filtro inválido. Se muestra el intervalo predeterminado.</p>}
 <section className="card"><form method="get" className="form"><input type="hidden" name="site" value={site}/>
 <label>Desde (UTC)<input type="date" name="from" required defaultValue={from} min="2000-01-01" max="2099-12-31"/></label>
 <label>Hasta inclusive (UTC)<input type="date" name="through" required defaultValue={through} min="2000-01-01" max="2099-12-31"/></label>
 <label>Condición<select name="event" defaultValue={event}><option value="">Todas las habilitadas</option>{Object.entries(AUTOMATION_EVENTS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><p className="hint">Máximo 31 días consecutivos.</p><button>Consultar</button></form></section>
 <section className="card"><h2>Resumen del periodo</h2><dl><dt>Evaluaciones</dt><dd>{s.total}</dd><dt>Condición cumplida</dt><dd>{s.matched}</dd><dt>Condición no cumplida</dt><dd>{s.not_matched}</dd><dt>Sin datos elegibles</dt><dd>{s.no_data}</dd><dt>Pendientes de revisión</dt><dd>{s.pending}</dd><dt>Revisiones confirmadas</dt><dd>{s.acknowledged}</dd><dt>Descartadas</dt><dd>{s.dismissed}</dd></dl><p className="hint">Revisión vigente al consultar; resumen de todo el filtro, no sólo de esta página.</p></section>
 {!rows.length?<p className="muted">No hay evaluaciones en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.run_id}><h2>{v.rule_code} · {labels[v.status]}</h2><p>{AUTOMATION_EVENTS[v.event_kind]}</p><p>{v.matched_count} de {v.examined_count} registros elegibles cumplen el umbral.</p><p>Evaluación: {v.evaluated_at}</p><p>{v.decision?REVIEW_DECISIONS[v.decision]+" · "+v.reviewed_at:"Pendiente de revisión"}</p><Link href={"/account/automation/results?"+new URLSearchParams({site,rule:v.rule_id})} prefetch={false}>Resultados de la regla</Link></article>)}
 <nav className="instruction-pagination" aria-label="Páginas del historial">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].run_id)} prefetch={false}>Siguiente</Link>}</nav>
 </AdminShell>;
}
