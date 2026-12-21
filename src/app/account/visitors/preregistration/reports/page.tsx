import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {isUuid} from "../../../../../identity.mjs";
import {VISITOR_PURPOSES} from "../../../../../visitors.mjs";
import {defaultVisitorReportRange,validVisitorReportRange,visitorReportState} from "../../../../../visitor-reports.mjs";
import {AdminShell} from "../../../../components/admin-shell";
export const dynamic="force-dynamic";
const labels:Record<string,string>={all:"Todos",planned:"Programadas",active:"En ventana",expired:"Vencidas sin llegada",cancelled:"Canceladas",present:"Presentes",departed:"Salieron"};
type Row={preregistration_id:string;visitor_name:string;purpose:string;post_id:string;post_name:string;starts_at:string;ends_at:string;time_zone:string;created_at:string;cancelled_at:string|null;visit_id:string|null;entered_at:string|null;exited_at:string|null;state:string};
type Report={format:string;organization_id:string;site_id:string;as_of:string;summary:Record<string,number>;rows:Row[]};
const utc=(s:string)=>new Date(s).toISOString().slice(0,16).replace("T"," ")+" UTC";
const local=(s:string,z:string)=>new Date(s).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;until?:string;post?:string;state?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","preregistration").maybeSingle();
 if(m.error)throw Error("Could not verify preregistration module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const defaults=defaultVisitorReportRange(),from=q.from??defaults.from,until=q.until??defaults.until,state=visitorReportState(q.state??"all"),post=q.post??"";
 const page=q.page===undefined?1:/^[1-9]\d{0,3}$/.test(q.page)?Number(q.page):0;
 const valid=validVisitorReportRange(from,until)&&state!==null&&(!post||isUuid(post))&&page>=1&&page<=2001;
 let report:Report|null=null,posts:{id:string;name:string}[]=[];
 if(site){
  const p=await supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",site.id).order("name").order("id");if(p.error)throw Error("Could not load posts");posts=p.data??[];
  if(post&&!posts.some(x=>x.id===post))redirect("/account?status=forbidden");
  if(valid){
   const r=await supabase.rpc("report_visitor_preregistrations",{p_org:org,p_site:site.id,p_from:from,p_until:until,p_post:post||null,p_state:state,p_offset:(page-1)*50});
   if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load report");
   report=r.data;if(!report||report.format!=="vorantheus-visitor-preregistration-v1"||report.organization_id!==org||report.site_id!==site.id||!Array.isArray(report.rows)||!report.summary)throw Error("Invalid report");
  }
 }
 const params=new URLSearchParams({site:site?.id??"",from,until,post,state:state??"all"});
 const href=(n:number)=>"/account/visitors/preregistration/reports?"+params+"&page="+n;
 return <AdminShell title="Seguimiento de visitantes" description={selected.name+" · Prerregistros por instalación"} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/visitors/preregistration"+(site?"?site="+site.id:"")}>Prerregistros</Link><Link className="nav-link" href={"/account/visitors"+(site?"?site="+site.id:"")}>Registro de entradas y salidas</Link></nav>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Desde (UTC)<input type="date" name="from" required defaultValue={from}/></label><label>Hasta, sin incluir (UTC)<input type="date" name="until" required defaultValue={until}/></label><label>Puesto<select name="post" defaultValue={post}><option value="">Todos</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state??"all"}>{Object.entries(labels).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><p className="hint">Periodo de inicio de ventana de hasta 31 días. Los estados reflejan la situación al consultar.</p><button>Consultar</button></form>
 <p className="hint">Al cambiar de instalación, selecciona Todos en puesto para consultar sus accesos.</p></section>
 {!valid&&<p role="alert" className="notice">Filtros inválidos. Revisa el periodo y la selección.</p>}
 {report&&<>
 <section className="card"><h2>Resumen del periodo</h2><p className="muted">Actualizado: {utc(report.as_of)} · {report.summary.total} prerregistros</p><div className="instruction-grid">{Object.entries(labels).filter(([k])=>k!=="all").map(([k,v])=><article key={k} className="shift-card"><strong>{report!.summary[k]}</strong><p>{v}</p></article>)}</div></section>
 <section className="card"><h2>Resultados · {report.summary.matching}</h2>{manager&&<form method="post" action={"/api/visitors/report?"+new URLSearchParams({org,site:site.id,from,until,post,state:state!})} className="form"><p className="hint">Exportación JSON sin nombres, máximo 500 filas. La descarga queda auditada.</p><button className="secondary" disabled={report.summary.matching>500}>Exportar reporte</button>{report.summary.matching>500&&<p>Reduce el periodo o filtra por estado y puesto.</p>}</form>}
 {report.rows.length===0?<p>No hay resultados.</p>:report.rows.slice(0,50).map(v=><article className="shift-card" key={v.preregistration_id}><strong>{v.visitor_name}</strong><p>{v.post_name} · {VISITOR_PURPOSES[v.purpose]} · {labels[v.state]}</p><p>{local(v.starts_at,v.time_zone)} – {local(v.ends_at,v.time_zone)} · {v.time_zone}</p>{v.entered_at&&<p>Entrada: {utc(v.entered_at)}</p>}{v.exited_at&&<p>Salida: {utc(v.exited_at)}</p>}{v.cancelled_at&&<p>Cancelación: {utc(v.cancelled_at)}</p>}<Link className="nav-link" href={"/account/visitors/preregistration/invitations?"+new URLSearchParams({site:site.id,id:v.preregistration_id})}>Historial de invitaciones</Link></article>)}
 <nav className="section-nav" aria-label="Paginación">{page>1&&<Link href={href(page-1)}>Anterior</Link>}{report.rows.length>50&&page<2001&&<Link href={href(page+1)}>Siguiente</Link>}</nav></section></>}
 </>}</AdminShell>;
}
