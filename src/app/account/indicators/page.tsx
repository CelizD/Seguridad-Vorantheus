import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canReadIndicators,validIndicatorCatalog,INDICATOR_DEFINITIONS} from "../../../indicators.mjs";
import type {IndicatorDefinition} from "../../../indicators.mjs";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadIndicators(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","indicators").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:IndicatorDefinition[]=[];
 if(site){
  const v=await supabase.rpc("list_indicator_definitions",{p_org:selected.id,p_site:site.id});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!validIndicatorCatalog(v.data))throw Error("Could not load indicator definitions");
  rows=v.data;
 }
 return <AdminShell title="Indicadores" description={selected.name+" · Catálogo de métricas"} email={user.email??""}>
 <p className="notice">Definiciones v1. El cálculo de resultados aún no está habilitado; no se muestran cifras simuladas ni datos de personas.</p>
 {sites.length?<section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button className="secondary">Consultar</button></form></section>:<p className="muted">No hay instalaciones disponibles.</p>}
 {rows.map(row=>{const d=INDICATOR_DEFINITIONS[row.metric_key];return <article className="card" key={row.metric_key}>
 <h2>{d.label}</h2><p>{d.definition}</p>
 <dl><dt>Unidad</dt><dd>{row.unit==="percent"?"Porcentaje":"Cantidad"}</dd><dt>Tipo</dt><dd>{row.temporal_kind==="period"?"Por periodo":"Instantánea"}</dd><dt>Fuente</dt><dd>{row.source_module==="monitoring"?"Monitoreo":"Equipo y activos"}</dd></dl>
 <p className="notice">{row.source_enabled?"Fuente habilitada · cálculo pendiente":"Fuente deshabilitada · sin cálculo"}</p></article>;})}
 </AdminShell>;
}
