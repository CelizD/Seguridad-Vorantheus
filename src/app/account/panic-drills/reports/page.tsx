import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canHandlePanicDrill,validDrillStatus,DRILL_STATUSES,DRILL_TARGETS,DRILL_REASONS,DRILL_REVIEWS,DRILL_OUTCOMES} from "../../../../panic-drills.mjs";
import {defaultDrillReportRange,validDrillReportRange} from "../../../../panic-drill-reports.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
const counts:Record<string,string>={total:"Simulacros registrados",pending:"Pendientes de reconocer",open_acknowledged:"Reconocidos abiertos",closed:"Cerrados",recognized:"Reconocimientos registrados",escalated:"Escalados",pending_review:"Revisión pendiente",reviewed:"Revisados",completed:"Completados",needs_review:"Cerrados que requieren revisión",requires_followup:"Revisión exige seguimiento"};
const durations:Record<string,[string,string]>={avg_ack_seconds:["Tiempo medio hasta reconocimiento","recognized"],avg_close_seconds:["Tiempo medio hasta cierre","closed"],avg_review_seconds:["Tiempo medio hasta revisión","reviewed"]};
type Row={drill_id:string;post_id:string;state:string;recorded_at:string;acknowledged_at:string|null;closed_at:string|null;outcome:string|null;escalated_at:string|null;escalation_target:string|null;escalation_reason:string|null;reviewed_at:string|null;review_result:string|null};
type Report={format:string;mode:string;dispatch:string;organization_id:string;site_id:string;as_of:string;summary:Record<string,number|null>;rows:Row[]};
const utc=(s:string)=>new Date(s).toISOString().slice(0,19).replace("T"," ")+" UTC";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;until?:string;post?:string;state?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!canHandlePanicDrill(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=["owner","admin"].includes(selected.role);
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","panic_drills").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const defaults=defaultDrillReportRange(),from=q.from??defaults.from,until=q.until??defaults.until,state=q.state??"all",post=q.post??"";
 const page=q.page===undefined?1:/^[1-9]\d{0,3}$/.test(q.page)?Number(q.page):0;
 const valid=validDrillReportRange(from,until)&&validDrillStatus(state)&&(!post||isUuid(post))&&page>=1&&page<=2001;
 let report:Report|null=null,posts:{id:string;name:string}[]=[];
 if(site){
  const p=await supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",site.id).order("name").order("id");if(p.error)throw Error("Could not load posts");posts=p.data??[];
  if(post&&!posts.some(x=>x.id===post))redirect("/account?status=forbidden");
  if(valid){
   const r=await supabase.rpc("report_panic_drills",{p_org:org,p_site:site.id,p_from:from,p_until:until,p_post:post||null,p_state:state,p_offset:(page-1)*50});
   if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load drill report");
   report=r.data;if(!report||report.format!=="vorantheus-panic-drill-history-v1"||report.mode!=="simulation"||report.dispatch!=="not_supported"||report.organization_id!==org||report.site_id!==site.id||!Array.isArray(report.rows)||!report.summary)throw Error("Invalid drill report");
  }
 }
 const params=new URLSearchParams({site:site?.id??"",from,until,post,state});
 const href=(n:number)=>"/account/panic-drills/reports?"+params+"&page="+n;
 return <AdminShell title="Historial y métricas de simulacros" description={selected.name+" · Sólo entrenamiento; no son indicadores de respuesta a emergencias reales."} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/panic-drills"+(site?"?site="+site.id:"")}>Bandeja de simulacros</Link></nav>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Desde (UTC)<input type="date" name="from" required defaultValue={from}/></label><label>Hasta, sin incluir (UTC)<input type="date" name="until" required defaultValue={until}/></label><label>Puesto<select name="post" defaultValue={post}><option value="">Todos</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}>{Object.entries(DRILL_STATUSES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><p className="hint">Periodo de registro de hasta 31 días. Los estados reflejan el momento de consulta y el filtro de estado sólo afecta las filas.</p><button>Consultar</button></form></section>
 {!valid&&<p role="alert" className="notice">Filtros inválidos. Revisa el periodo y la selección.</p>}
 {report&&<>
 <section className="card"><h2>Resumen del periodo</h2><p className="muted">Actualizado: {utc(report.as_of)}</p><div className="instruction-grid">{Object.entries(counts).map(([k,v])=><article key={k} className="shift-card"><strong>{report!.summary[k]}</strong><p>{v}</p></article>)}</div></section>
 <section className="card"><h2>Tiempos de los ejercicios</h2><div className="instruction-grid">{Object.entries(durations).map(([k,[v,n]])=><article className="shift-card" key={k}><strong>{report!.summary[k]===null?"Sin datos":report!.summary[k]+" s"}</strong><p>{v} · {report!.summary[n]} ejercicios con evento</p></article>)}</div><p className="hint">Promedios únicamente de ejercicios con el evento registrado, no un SLA ni tiempo de respuesta real.</p></section>
 {manager&&<section className="card"><h2>Exportación agregada</h2><form method="post" action={"/api/panic-drills/metrics?"+new URLSearchParams({org,site:site.id,from,until})} className="form"><p className="hint">JSON de toda la instalación y periodo, sin filtros de puesto/estado, sin filas individuales ni identificadores de personas. Se omiten promedios de menos de cinco ejercicios; los conteos aún pueden ser sensibles. La exportación queda auditada.</p><button className="secondary">Exportar métricas</button></form></section>}
 <section className="card"><h2>Historial · {report.summary.matching}</h2>{report.rows.length===0?<p>No hay resultados.</p>:report.rows.slice(0,50).map(d=><article key={d.drill_id} className="shift-card"><strong>{DRILL_STATUSES[d.state]} · {posts.find(p=>p.id===d.post_id)?.name??"Puesto"}</strong><p>Registro: {utc(d.recorded_at)}</p>{d.acknowledged_at&&<p>Reconocimiento: {utc(d.acknowledged_at)}</p>}{d.escalated_at&&<p>Escalamiento: {DRILL_TARGETS[d.escalation_target??""]} · {DRILL_REASONS[d.escalation_reason??""]} · {utc(d.escalated_at)}</p>}{d.reviewed_at&&<p>Revisión: {DRILL_REVIEWS[d.review_result??""]} · {utc(d.reviewed_at)}</p>}{d.closed_at&&<p>Cierre: {DRILL_OUTCOMES[d.outcome??""]} · {utc(d.closed_at)}</p>}<small>Simulacro · {d.drill_id}</small></article>)}
 <nav className="section-nav" aria-label="Paginación">{page>1&&<Link href={href(page-1)}>Anterior</Link>}{report.rows.length>50&&page<2001&&<Link href={href(page+1)}>Siguiente</Link>}</nav></section></>}
 </>}</AdminShell>;
}
