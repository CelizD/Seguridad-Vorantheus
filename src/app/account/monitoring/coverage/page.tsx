import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canViewMonitoring,monitoringPage,MONITORING_PAGE_SIZE} from "../../../../monitoring.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {saveCoverageTarget} from "./actions";
export const dynamic="force-dynamic";
type Coverage={post_id:string;post_name:string;as_of:string;required_count:number|null;scheduled_now:number;confirmed_now:number;planned_gap:number|null;confirmed_gap:number|null};
const messages:Record<string,string>={saved:"Dotación actualizada.",invalid:"Revisa el puesto y la dotación (1–1000).",failed:"No se pudo actualizar la dotación.",selection:"Cambió la empresa seleccionada."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewMonitoring(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring configuration");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const q=await searchParams,page=monitoringPage(q.page),sites=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:Coverage[]=[];
 if(site){const r=await supabase.rpc("coverage_overview",{p_org:selected.id,p_site:site.id,p_offset:(page-1)*MONITORING_PAGE_SIZE});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load coverage");}rows=r.data??[];}
 const editable=["owner","admin"].includes(selected.role);
 const href=(n:number)=>"/account/monitoring/coverage?"+new URLSearchParams({site:site?.id??"",page:String(n)});
 return <AdminShell title="Cobertura de puestos" description={selected.name+" · Dotación y faltantes"} email={user.email??""} back="/account/monitoring">
 <p className="notice">Vista base de dotación mínima constante. Las excepciones semanales y los faltantes futuros se muestran en el calendario. La asistencia confirmada no garantiza presencia física; los registros offline sin sincronizar no cuentan. Sin meta significa sin evaluar, no cobertura completa.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {!site?<section className="card"><p>Sin instalaciones disponibles.</p></section>:<>
 <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Actualizar consulta</button></form>
 <Link className="nav-link" href={"/account/monitoring/coverage/calendar?"+new URLSearchParams({site:site.id})} prefetch={false}>Calendario y reglas semanales</Link>
 {rows[0]&&<p className="muted">Corte: {new Date(rows[0].as_of).toISOString().replace("T"," ").slice(0,19)} UTC</p>}</section>
 <div className="shift-grid">{rows.slice(0,MONITORING_PAGE_SIZE).map(r=><section key={r.post_id} className="card shift-card">
 <div className="split-title"><h2>{r.post_name}</h2><span className={"state-pill "+(r.confirmed_gap===null?"neutral":r.confirmed_gap?"warning":"positive")}>{r.confirmed_gap===null?"Sin meta":r.confirmed_gap?"Faltan "+r.confirmed_gap:"Meta registrada alcanzada"}</span></div>
 <div className="shift-attendance">{[["Dotación mínima",r.required_count],["Programados",r.scheduled_now],["Confirmados",r.confirmed_now],["Faltante programado",r.planned_gap],["Faltante confirmado",r.confirmed_gap]].map(([label,value])=><div key={label}><small>{label}</small><strong>{value??"Sin meta"}</strong></div>)}</div>
 {editable&&<><form className="form" action={saveCoverageTarget}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="post" value={r.post_id}/><input type="hidden" name="page" value={page}/><label>Dotación mínima<input type="number" name="required" min={1} max={1000} defaultValue={r.required_count??undefined} required/></label><button>Guardar dotación</button></form>
 {r.required_count!==null&&<form action={saveCoverageTarget}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="post" value={r.post_id}/><input type="hidden" name="page" value={page}/><input type="hidden" name="remove" value="true"/><button className="secondary">Quitar meta</button></form>}</>}
 </section>)}</div>
 {rows.length===0&&<section className="card"><p>Sin puestos en esta página.</p></section>}
 <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>MONITORING_PAGE_SIZE&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}
 </AdminShell>;
}
