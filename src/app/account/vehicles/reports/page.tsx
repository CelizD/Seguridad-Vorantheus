import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {VEHICLE_TYPES,VEHICLE_USAGES} from "../../../../vehicles.mjs";
import {defaultVehicleReportRange,validVehicleReportRange,vehicleReportState,validVehicleReportType,validVehicleReportUsage} from "../../../../vehicle-reports.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
const labels:Record<string,string>={all:"Todos",present:"Presentes",departed:"Salieron"};
const metrics:Record<string,string>={total:"Entradas del periodo",present:"Presentes del periodo",departed:"Con salida registrada",linked:"Vinculados a visitas",legacy:"Registros anteriores a validación",current_present:"Presentes actualmente (todos los periodos)"};
type Row={movement_id:string;vehicle_id:string;vehicle_code:string;plate:string;country_code:string;region_code:string;vehicle_type:string;usage_type:string;post_name:string;entered_at:string;exited_at:string|null;state:string;linked:boolean;access_validation:string;duration_seconds:number};
type Report={format:string;organization_id:string;site_id:string;as_of:string;summary:Record<string,number>;rows:Row[]};
const utc=(s:string)=>new Date(s).toISOString().slice(0,16).replace("T"," ")+" UTC";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;until?:string;post?:string;state?:string;type?:string;usage?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","vehicles").maybeSingle();
 if(m.error)throw Error("Could not verify vehicle module");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const defaults=defaultVehicleReportRange(),from=q.from??defaults.from,until=q.until??defaults.until,state=vehicleReportState(q.state??"all"),post=q.post??"",type=q.type??"",usage=q.usage??"";
 const page=q.page===undefined?1:/^[1-9]\d{0,3}$/.test(q.page)?Number(q.page):0;
 const valid=validVehicleReportRange(from,until)&&state!==null&&validVehicleReportType(type)&&validVehicleReportUsage(usage)&&(!post||isUuid(post))&&page>=1&&page<=2001;
 let report:Report|null=null,posts:{id:string;name:string}[]=[];
 if(site){
  const p=await supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",site.id).order("name").order("id");if(p.error)throw Error("Could not load posts");posts=p.data??[];
  if(post&&!posts.some(x=>x.id===post))redirect("/account?status=forbidden");
  if(valid){
   const r=await supabase.rpc("report_vehicle_movements",{p_org:org,p_site:site.id,p_from:from,p_until:until,p_post:post||null,p_state:state,p_type:type||null,p_usage:usage||null,p_offset:(page-1)*50});
   if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load report");
   report=r.data;if(!report||report.format!=="vorantheus-vehicle-movements-v1"||report.organization_id!==org||report.site_id!==site.id||!Array.isArray(report.rows)||!report.summary)throw Error("Invalid report");
  }
 }
 const params=new URLSearchParams({site:site?.id??"",from,until,post,state:state??"all",type,usage});
 const href=(n:number)=>"/account/vehicles/reports?"+params+"&page="+n;
 return <AdminShell title="Seguimiento de vehículos" description={selected.name+" · Movimientos por instalación"} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/vehicles"+(site?"?site="+site.id:"")}>Catálogo de vehículos</Link></nav>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Desde (UTC)<input type="date" name="from" required defaultValue={from}/></label><label>Hasta, sin incluir (UTC)<input type="date" name="until" required defaultValue={until}/></label><label>Puesto<select name="post" defaultValue={post}><option value="">Todos</option>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state??"all"}>{Object.entries(labels).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label>Tipo<select name="type" defaultValue={type}><option value="">Todos</option>{Object.entries(VEHICLE_TYPES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label>Uso<select name="usage" defaultValue={usage}><option value="">Todos</option>{Object.entries(VEHICLE_USAGES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><p className="hint">Periodo de entrada de hasta 31 días. Los estados reflejan la situación al consultar; la presencia actual incluye entradas anteriores.</p><button>Consultar</button></form>
 <p className="hint">Al cambiar de instalación, selecciona Todos en puesto para consultar sus accesos.</p></section>
 {!valid&&<p role="alert" className="notice">Filtros inválidos. Revisa el periodo y la selección.</p>}
 {report&&<>
 <section className="card"><h2>Resumen del periodo</h2><p className="muted">Actualizado: {utc(report.as_of)} · {report.summary.total} movimientos</p><div className="instruction-grid">{Object.entries(metrics).map(([k,v])=><article key={k} className="shift-card"><strong>{report!.summary[k]}</strong><p>{v}</p></article>)}</div></section>
 <section className="card"><h2>Resultados · {report.summary.matching}</h2>{manager&&<form method="post" action={"/api/vehicles/report?"+new URLSearchParams({org,site:site.id,from,until,post,state:state!,type,usage})} className="form"><p className="hint">Exportación JSON sin matrículas, códigos ni identificadores de visitas; máximo 500 filas. La descarga queda auditada.</p><button className="secondary" disabled={report.summary.matching>500}>Exportar reporte</button>{report.summary.matching>500&&<p>Reduce el periodo o aplica más filtros.</p>}</form>}
 {report.rows.length===0?<p>No hay resultados.</p>:report.rows.slice(0,50).map(v=><article className="shift-card" key={v.movement_id}><strong>{v.vehicle_code} · {v.plate} ({v.country_code}/{v.region_code})</strong><p>{v.post_name} · {VEHICLE_TYPES[v.vehicle_type]} · {VEHICLE_USAGES[v.usage_type]} · {labels[v.state]}</p><p>Entrada: {utc(v.entered_at)}</p>{v.exited_at&&<p>Salida: {utc(v.exited_at)}</p>}<p>Estancia: {Math.floor(v.duration_seconds/60)} min · {v.linked?"Vinculado a visita":v.access_validation==="legacy_recorded"?"Registro anterior a validación":"Validación de catálogo"}</p></article>)}
 <nav className="section-nav" aria-label="Paginación">{page>1&&<Link href={href(page-1)}>Anterior</Link>}{report.rows.length>50&&page<2001&&<Link href={href(page+1)}>Siguiente</Link>}</nav></section></>}
 </>}</AdminShell>;
}
