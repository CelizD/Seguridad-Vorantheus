import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canViewTeamLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {INCIDENT_STATES,incidentState,NOTE_LIMIT} from "../../../incidents.mjs";
import {AdminShell} from "../../components/admin-shell";
import {IncidentCard,incidentTime,type IncidentRow} from "../../guard/incidents/shared";
import {updateIncident} from "./actions";
export const dynamic="force-dynamic";
type Transition={transition_id:string;previous_status:string;new_status:string;note:string;recorded_at:string;actor_user_id:string};
const messages:Record<string,string>={saved:"Seguimiento guardado.",stale:"El estado cambió. Consulta de nuevo antes de continuar.",invalid:"Revisa el estado y la nota.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo registrar el seguimiento."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string;state?:string;incident?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewTeamLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page),state=incidentState(query.state);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(error)throw Error("Could not load sites");
 const site=(sites??[]).find(s=>s.id===query.site)??sites?.[0];let rows:IncidentRow[]=[],timeline:Transition[]=[];
 if(site){const r=await supabase.rpc("list_incidents",{p_org:selected.id,p_site:site.id,p_own:false,p_state:state,p_offset:(page-1)*20});if(r.error)throw Error("Could not load incidents");rows=r.data??[];}
 const expanded=rows.slice(0,20).find(row=>row.incident_id===query.incident);
 if(expanded){const r=await supabase.rpc("list_incident_transitions",{p_org:selected.id,p_incident:expanded.incident_id});if(r.error)throw Error("Could not load timeline");timeline=r.data??[];}
 const href=(n:number,incident="")=>"/account/incidents?"+new URLSearchParams({site:site?.id??"",state,page:String(n),incident});
 return <AdminShell title="Gestión de incidentes" description={selected.name+" · Seguimiento por instalación"} email={user.email??""}>
 {query.status&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todos</option>{Object.entries(INCIDENT_STATES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Consultar</button></form></section>
 <div className="instruction-grid">{!rows.length?<p>No hay incidentes en esta página.</p>:rows.slice(0,20).map(row=><IncidentCard key={row.incident_id} row={row}>
 <Link href={href(page,row.incident_id)} className="nav-link" prefetch={false}>Ver seguimiento</Link>
 {expanded?.incident_id===row.incident_id&&<section><h3>Historial</h3>{!timeline.length?<p>No hay cambios de estado.</p>:timeline.map(t=><div key={t.transition_id}><strong>{INCIDENT_STATES[t.previous_status]} → {INCIDENT_STATES[t.new_status]}</strong><p>{incidentTime(t.recorded_at)}</p><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{t.note}</p></div>)}</section>}
 {row.status!=="resolved"&&<form className="form" action={updateIncident}>
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="incident" value={row.incident_id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="expected" value={row.status}/><input type="hidden" name="next" value={row.status==="open"?"in_review":"resolved"}/>
 <label>Nota de seguimiento<textarea name="note" required rows={3} maxLength={NOTE_LIMIT}/></label><button>{row.status==="open"?"Iniciar revisión":"Marcar resuelto"}</button></form>}
 </IncidentCard>)}</div>
 <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}</AdminShell>;
}
