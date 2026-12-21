import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {canReadIndicators,indicatorDays,validIndicatorReport,INDICATOR_DEFINITIONS} from "../../../../indicators.mjs";
import type {IndicatorReport,IndicatorReportRow} from "../../../../indicators.mjs";
export const dynamic="force-dynamic";
const fmt=(n:number)=>n.toLocaleString("es-MX",{maximumFractionDigits:2});
function display(row:IndicatorReportRow){
 if(row.status==="suppressed")return "Oculto por privacidad";
 if(row.status==="source_disabled")return "Fuente deshabilitada";
 if(row.status==="no_data"||row.value===null)return "Sin datos";
 return fmt(row.value)+(row.unit==="percent"?" %":"");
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
 const days=indicatorDays(q.days);let report:IndicatorReport|null=null;
 if(site){
  const v=await supabase.rpc("get_indicator_report",{p_org:selected.id,p_site:site.id,p_days:days});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!validIndicatorReport(v.data,selected.id,site.id,days))throw Error("Could not load indicator report");
  report=v.data;
 }
 return <AdminShell title="Reportes de indicadores" description={selected.name+" · Reporte agregado"} email={user.email??""}>
 <p><Link href={"/account/indicators?"+new URLSearchParams({...(site?{site:site.id}:{}),days:String(days)})} prefetch={false}>Volver a indicadores</Link></p>
 {!site?<section className="card"><p>No hay instalaciones disponibles.</p></section>:<>
 <section className="card section-card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo de rondines (UTC)<select name="days" defaultValue={days}><option value={7}>7 días</option><option value={30}>30 días</option></select></label><button>Consultar</button></form></section>
 {report&&<>
 <p className="muted">Instalación: <strong>{site.name}</strong> · {report.from_day} a {report.to_day} UTC (día actual parcial). Corte: <time dateTime={report.as_of}>{new Date(report.as_of).toISOString().replace("T"," ").slice(0,19)} UTC</time></p>
 <section className="card section-card">
 <h2>Resumen del reporte</h2>
 <p className="notice">Protección de grupos pequeños: se ocultan resultados con muestras inferiores a {report.privacy_threshold} o conteos positivos inferiores a ese umbral, incluidos complementos. No garantiza anonimización.</p>
 <div className="table-wrap" role="region" aria-label="Resumen agregado" tabIndex={0}><table className="admin-table"><thead><tr><th scope="col">Indicador</th><th scope="col">Ámbito temporal</th><th scope="col">Resultado</th><th scope="col">Base</th></tr></thead>
 <tbody>{report.rows.map(row=><tr key={row.metric_key}><th scope="row">{INDICATOR_DEFINITIONS[row.metric_key].label}</th><td>{row.temporal_kind==="period"?"Periodo UTC":"Instantánea actual"}</td><td>{display(row)}</td><td>{row.status==="ok"&&row.denominator!==null&&row.numerator!==null?row.metric_key==="patrol_completion_pct"?fmt(row.numerator)+" / "+fmt(row.denominator):fmt(row.denominator)+" puestos":"—"}</td></tr>)}</tbody></table></div>
 </section>
 <section className="card section-card"><h2>Exportación autorizada</h2>
 <form method="post" action={"/api/indicators/report?"+new URLSearchParams({org:selected.id,site:site.id,days:String(days)})} className="form">
 <p>El archivo JSON se recalcula al descargar, aplica la misma protección y registra la operación en auditoría. No contiene la serie diaria, datos individuales ni nombres de personas.</p>
 <p className="muted">Una vez descargado, la copia queda bajo tu responsabilidad. No lo compartas sin autorización.</p>
 <button className="secondary">Exportar reporte JSON</button></form>
 </section></>}
 </>}
 </AdminShell>;
}
