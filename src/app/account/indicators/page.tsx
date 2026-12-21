import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canReadIndicators,indicatorDays,validIndicatorDashboard,INDICATOR_DEFINITIONS} from "../../../indicators.mjs";
import type {IndicatorDashboard,IndicatorValue} from "../../../indicators.mjs";
export const dynamic="force-dynamic";
const number=(n:number)=>n.toLocaleString("es-MX",{maximumFractionDigits:2});
function formatValue(row:IndicatorValue){
 if(row.status==="source_disabled")return "Deshabilitada";
 if(row.status==="no_data"||row.value===null)return "Sin datos";
 return number(row.value)+(row.unit==="percent"?" %":"");
}
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;days?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadIndicators(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","indicators").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const days=indicatorDays(q.days);let dashboard:IndicatorDashboard|null=null;
 if(site){
  const v=await supabase.rpc("get_indicator_dashboard",{p_org:selected.id,p_site:site.id,p_days:days});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!validIndicatorDashboard(v.data)||v.data.snapshot.days!==days)throw Error("Could not load indicator dashboard");
  dashboard=v.data;
 }
 const snapshot=dashboard?.snapshot;
 const patrol=snapshot?.rows.find(row=>row.metric_key==="patrol_completion_pct");
 const snapshots=snapshot?.rows.filter(row=>row.temporal_kind==="snapshot")??[];
 return <AdminShell title="Indicadores" description={selected.name+" · Seguimiento por instalación"} email={user.email??""}>
 {!site?<section className="card"><p>No hay instalaciones disponibles.</p></section>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo de rondines (UTC)<select name="days" defaultValue={days}><option value={7}>7 días</option><option value={30}>30 días</option></select></label><button>Actualizar consulta</button></form></section>
 {snapshot&&dashboard&&patrol&&<>
 <p className="muted">Instalación: <strong>{site.name}</strong> · Corte: <time dateTime={snapshot.as_of}>{new Date(snapshot.as_of).toISOString().replace("T"," ").slice(0,19)} UTC</time></p>
 <div className="indicator-summary">
 <article className="card indicator-kpi"><span className="muted">Periodo de {days} días</span><h2>{INDICATOR_DEFINITIONS[patrol.metric_key].label}</h2><strong className="indicator-value">{formatValue(patrol)}</strong>
 {patrol.status==="ok"&&patrol.numerator!==null&&patrol.denominator!==null?<p>{number(patrol.numerator)} de {number(patrol.denominator)} evaluables</p>:<p className="muted">{patrol.status==="source_disabled"?"Fuente de monitoreo deshabilitada.":"No hay rondines evaluables en el periodo."}</p>}
 <details><summary>Cómo se calcula</summary><p>{INDICATOR_DEFINITIONS[patrol.metric_key].definition}</p></details></article>
 {snapshots.map(row=><article className="card indicator-kpi" key={row.metric_key}><span className="muted">Instantánea actual</span><h2>{INDICATOR_DEFINITIONS[row.metric_key].label}</h2><strong className="indicator-value">{formatValue(row)}</strong>
 {row.status==="ok"&&row.metric_key==="coverage_gap_posts"&&row.denominator!==null?<p>De {number(row.denominator)} puestos con objetivo</p>:<p className="muted">{row.status==="source_disabled"?"Fuente deshabilitada.":row.status==="no_data"?"Sin objetivos configurados.":"Registros abiertos al corte."}</p>}
 <details><summary>Cómo se calcula</summary><p>{INDICATOR_DEFINITIONS[row.metric_key].definition}</p></details></article>)}
 </div>
 <section className="card indicator-trend" aria-labelledby="patrol-trend">
 <h2 id="patrol-trend">Rondines completados por día</h2>
 <p className="muted">{snapshot.from_day} a {snapshot.to_day} UTC · El día actual es parcial. El porcentaje del periodo se pondera por los rondines evaluables, no por el promedio de días.</p>
 {patrol.status==="source_disabled"?<p className="notice">Monitoreo deshabilitado. No se consultó el historial.</p>:<>
 {patrol.status==="no_data"&&<p className="notice">No hay rondines evaluables durante esta ventana.</p>}
 <div className="table-wrap" tabIndex={0} role="region" aria-label="Serie diaria de rondines"><table className="admin-table indicator-table">
 <thead><tr><th scope="col">Fecha UTC</th><th scope="col">Completados</th><th scope="col">Evaluables</th><th scope="col">Porcentaje</th></tr></thead>
 <tbody>{dashboard.patrol_daily.map(row=><tr key={row.day}><th scope="row"><time dateTime={row.day}>{row.day}</time>{row.day===snapshot.to_day&&<small className="indicator-current">Parcial</small>}</th><td>{number(row.numerator)}</td><td>{number(row.denominator)}</td><td>
 {row.value===null?<span className="muted">Sin datos</span>:<div className="indicator-bar"><progress value={row.value} max={100} aria-label={"Rondines completados el "+row.day}/><strong>{number(row.value)} %</strong></div>}
 </td></tr>)}</tbody></table></div></>}
 </section>
 <p><Link className="nav-link" href={"/account/indicators/reports?"+new URLSearchParams({site:site.id,days:String(days)})} prefetch={false}>Reportes y exportación</Link></p>
 <p className="muted">Cobertura y mantenimiento describen el estado actual; no se reconstruyen ni se guardan históricos de esas instantáneas.</p>
 </>}
 </>}
 </AdminShell>;
}
