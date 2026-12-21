import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageEmergencyPoints,validEmergencyCoordination,emergencyCoordinationStates,emergencyCoordinationLabels,emergencyScenarioLabels,emergencyModeLabels,emergencyDocumentationLabels} from "../../../../emergencies.mjs";
import type {EmergencyCoordination} from "../../../../emergencies.mjs";
import {CoordinationForm} from "./coordination-form";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;state?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageEmergencyPoints(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:{id:string;name:string}[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const state=q.state==="registered"||q.state==="reviewed"||q.state==="closed"?q.state:"all",after=isUuid(q.after)?q.after:null;
 let rows:EmergencyCoordination[]=[];
 if(site){
  const v=await supabase.rpc("list_emergency_simulation_coordination",{p_org:selected.id,p_site:site.id,p_after:after,p_state:state});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validEmergencyCoordination))throw Error("Could not load simulation coordination");
  rows=v.data;
 }
 const href=(cursor?:string)=>"/account/emergencies/coordination?"+new URLSearchParams({site:site?.id??"",state,...(cursor?{after:cursor}:{})});
 return <AdminShell title="Seguimiento de emergencias simuladas" description={selected.name+" · Coordinación administrativa"} email={user.email??""}>
 <p><Link href="/account/emergencies" prefetch={false}>Volver a referencias de coordinación</Link> · <Link href={"/account/emergencies/history"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Historial y reportes</Link></p>
 <p className="notice">SOLO SIMULACIÓN. Revisar o cerrar un registro no indica resolución de una emergencia real, ni activa comunicación, instrucciones o despacho.</p>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todos</option>{emergencyCoordinationStates.map(s=><option key={s} value={s}>{emergencyCoordinationLabels[s]}</option>)}</select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Eventos simulados · {site.name}</h2>{!rows.length?<p>No hay registros en esta página.</p>:<div className="table-wrap" role="region" aria-label="Eventos simulados" tabIndex={0}><table className="admin-table"><thead><tr><th scope="col">Escenario</th><th scope="col">Modalidad y documentación</th><th scope="col">Registro UTC</th><th scope="col">Estado</th><th scope="col">Acción</th></tr></thead><tbody>{rows.slice(0,50).map(v=><tr key={v.event_id}><th scope="row">{emergencyScenarioLabels[v.scenario_kind]}<br/><code>{v.event_id}</code></th><td>{emergencyModeLabels[v.exercise_mode]} · {emergencyDocumentationLabels[v.documentation_kind]}</td><td><time dateTime={v.recorded_at}>{new Date(v.recorded_at).toISOString().slice(0,19).replace("T"," ")}</time></td><td>{emergencyCoordinationLabels[v.state]}<br/><time dateTime={v.state_at}>{new Date(v.state_at).toISOString().slice(0,19).replace("T"," ")}</time></td><td>{v.version===2?"Sin acciones":<CoordinationForm key={v.event_id+":"+v.version} organization={selected.id} site={site.id} event={v.event_id} version={v.version} request={randomUUID()}/>}</td></tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas de eventos">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].event_id)} prefetch={false}>Siguiente</Link>}</nav></section>
 </>}
 </AdminShell>;
}
