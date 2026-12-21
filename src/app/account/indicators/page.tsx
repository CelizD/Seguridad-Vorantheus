import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canReadIndicators,indicatorDays,validIndicatorSnapshot,INDICATOR_DEFINITIONS} from "../../../indicators.mjs";
import type {IndicatorSnapshot} from "../../../indicators.mjs";
export const dynamic="force-dynamic";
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
 const days=indicatorDays(q.days);let snapshot:IndicatorSnapshot|null=null;
 if(site){
  const v=await supabase.rpc("get_indicator_values",{p_org:selected.id,p_site:site.id,p_days:days});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!validIndicatorSnapshot(v.data)||v.data.days!==days)throw Error("Could not load indicator values");
  snapshot=v.data;
 }
 return <AdminShell title="Indicadores" description={selected.name+" · Indicadores operativos"} email={user.email??""}>
 <p className="notice">Definiciones v1 · resultados agregados de la instalación. Las instantáneas son actuales y no cambian el periodo histórico.</p>
 {sites.length?<section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo de rondines (UTC)<select name="days" defaultValue={days}><option value={7}>7 días</option><option value={30}>30 días</option></select></label><button className="secondary">Consultar</button></form></section>:<p className="muted">No hay instalaciones disponibles.</p>}
 {snapshot&&<p className="muted">Periodo UTC: {snapshot.from_day} a {snapshot.to_day} (día actual parcial) · Consulta: <time dateTime={snapshot.as_of}>{snapshot.as_of}</time></p>}
 {(snapshot?.rows??[]).map(row=>{const d=INDICATOR_DEFINITIONS[row.metric_key];return <article className="card" key={row.metric_key}>
 <h2>{d.label}</h2><p>{d.definition}</p>
 <dl><dt>Unidad</dt><dd>{row.unit==="percent"?"Porcentaje":"Cantidad"}</dd><dt>Tipo</dt><dd>{row.temporal_kind==="period"?"Por periodo":"Instantánea"}</dd><dt>Fuente</dt><dd>{row.source_module==="monitoring"?"Monitoreo":"Equipo y activos"}</dd></dl>
 <p className="notice">{row.status==="source_disabled"?"Fuente deshabilitada · sin cálculo":row.status==="no_data"?"Sin datos":(row.value??"—")+(row.unit==="percent"?" %":"")}</p>{row.status==="ok"&&row.denominator!==null&&<p className="muted">{row.metric_key==="coverage_gap_posts"?"Puestos configurados":"Rondines completados / evaluables"}: {row.metric_key==="coverage_gap_posts"?row.denominator:row.numerator+" / "+row.denominator}</p>}</article>;})}
 </AdminShell>;
}
