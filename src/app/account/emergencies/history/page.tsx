import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageEmergencyPoints,validEmergencyHistory,validEmergencyReport,emergencyScenarioLabels,emergencyCoordinationLabels} from "../../../../emergencies.mjs";
import type {EmergencyHistory,EmergencyReport,EmergencyReportKey} from "../../../../emergencies.mjs";
export const dynamic="force-dynamic";
const labels:Record<EmergencyReportKey,string>={registered:"Registros simulados",reviewed:"Revisiones simuladas",closed:"Cierres simulados"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;days?:string;at?:string;id?:string;kind?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageEmergencyPoints(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const days=q.days==="30"?30:7;
 const after=typeof q.at==="string"&&q.at.length<=40&&Number.isFinite(Date.parse(q.at))&&typeof q.id==="string"&&isUuid(q.id)&&(q.kind==="registered"||q.kind==="reviewed"||q.kind==="closed")?{at:q.at,id:q.id,kind:q.kind}:null;
 let rows:EmergencyHistory[]=[],report:EmergencyReport|null=null;
 if(site){
  const [v,b]=await Promise.all([supabase.rpc("list_emergency_simulation_history",{p_org:selected.id,p_site:site.id,p_days:days,p_after_at:after?.at??null,p_after_id:after?.id??null,p_after_kind:after?.kind??null}),supabase.rpc("get_emergency_simulation_report",{p_org:selected.id,p_site:site.id,p_days:days})]);
  if(v.error?.code==="42501"||b.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error?.code==="22023"&&after)redirect("/account/emergencies/history?"+new URLSearchParams({site:site.id,days:String(days)}));
  if(v.error||b.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validEmergencyHistory)||!validEmergencyReport(b.data,selected.id,site.id,days))throw Error("Could not load emergency simulation history");
  rows=v.data;report=b.data;
 }
 const href=(row?:EmergencyHistory)=>"/account/emergencies/history?"+new URLSearchParams({site:site?.id??"",days:String(days),...(row?{at:row.event_at,id:row.event_id,kind:row.event_kind}:{})});
 return <AdminShell title="Historial y reportes de emergencias simuladas" description={selected.name+" · Consulta autorizada"} email={user.email??""}>
 <p><Link href="/account/emergencies" prefetch={false}>Volver a referencias de coordinación</Link> · <Link href={"/account/emergencies/coordination"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Seguimiento administrativo</Link></p>
 {!site||!report?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Periodo UTC<select name="days" defaultValue={days}><option value="7">7 días</option><option value="30">30 días</option></select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Registros, revisiones y cierres simulados</h2><p className="muted">SOLO SIMULACIÓN. Cada registro, revisión o cierre se cuenta por su fecha. El identificador interno permite relacionarlos sin exponer identidades de operadores o administradores.</p>{rows.length===0?<p>No hay eventos en esta página.</p>:<div className="table-wrap" role="region" tabIndex={0} aria-label="Historial de emergencias simuladas"><table className="admin-table"><thead><tr><th scope="col">Fecha UTC</th><th scope="col">Evento</th><th scope="col">Tipo</th><th scope="col">Evento interno</th></tr></thead><tbody>{rows.slice(0,50).map(row=><tr key={row.event_id+":"+row.event_kind}><td><time dateTime={row.event_at}>{new Date(row.event_at).toISOString().slice(0,19).replace("T"," ")}</time></td><th scope="row">{emergencyCoordinationLabels[row.event_kind]}</th><td>{emergencyScenarioLabels[row.scenario_kind]}</td><td><code>{row.event_id}</code></td></tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas de historial">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49])} prefetch={false}>Siguiente</Link>}</nav></section>
 <section className="card"><h2>Reporte agregado</h2><p>{report.from_day} a {report.to_day} UTC · Día actual parcial. Se cuentan registros, revisiones y cierres por su propia fecha, incluso cuando la simulación empezó antes del periodo.</p><p className="notice">Los grupos de 1 a 4 registros se ocultan. Cero significa ausencia de eventos del grupo. No acredita respuesta a emergencias reales ni garantiza anonimato.</p><div className="table-wrap"><table className="admin-table"><thead><tr><th scope="col">Grupo</th><th scope="col">Registros</th></tr></thead><tbody>{report.rows.map(row=><tr key={row.key}><th scope="row">{labels[row.key]}</th><td>{row.status==="suppressed"?"Protegido":row.count}</td></tr>)}</tbody></table></div>
 <form method="post" action={"/api/emergencies/report?"+new URLSearchParams({org:selected.id,site:site.id,days:String(days)})}><button>Descargar reporte JSON</button></form><p className="muted">La exportación se recalcula y audita; no incluye filas individuales ni identificadores de eventos.</p></section>
 </>}
 </AdminShell>;
}
