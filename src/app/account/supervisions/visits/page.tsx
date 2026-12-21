import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES} from "../../../../attendance.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {planVisit,cancelVisit,completeVisit} from "./actions";
export const dynamic="force-dynamic";
type Candidate={user_id:string;display_name:string|null};
type Visit={visit_id:string;supervisor_id:string;display_name:string|null;starts_at:string;ends_at:string;time_zone:string;state:string;completed_at:string|null;report_id:string|null};
const states:Record<string,string>={planned:"Programada",active:"En ventana",overdue:"Vencida",cancelled:"Cancelada",completed:"Completada",completed_late:"Completada fuera de ventana"};
const messages:Record<string,string>={planned:"Visita programada.",cancelled:"Visita cancelada; se conserva el historial.",completed:"Visita completada y supervisión registrada.",invalid:"Revisa los campos, el horario y la asignación.",overlap:"El supervisor ya tiene una visita programada que coincide.",unavailable:"La visita no está disponible para esta operación.",failed:"No se pudo completar la operación.",selection:"Cambió la empresa seleccionada."};
const items={presence:"Presencia del personal",uniform:"Uniforme",logbook:"Bitácora",equipment:"Equipo",site_condition:"Condiciones de la instalación"};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export default async function VisitsPage({searchParams}:{searchParams:Promise<{site?:string;after?:string;candidateAfter?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams,org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","supervision").maybeSingle();
 if(m.error)throw Error("Could not verify supervision module");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const after=typeof q.after==="string"&&isUuid(q.after)?q.after:null,candidateAfter=typeof q.candidateAfter==="string"&&isUuid(q.candidateAfter)?q.candidateAfter:null;
 let visits:Visit[]=[],candidates:Candidate[]=[];
 if(site){
  const v=await supabase.rpc("list_supervision_visits",{p_org:org,p_site:site.id,p_after:after});
  if(v.error){if(v.error.code==="42501")redirect("/account?status=forbidden");if(v.error.code==="22023")redirect("/account/supervisions/visits?site="+site.id);throw Error("Could not load visits");}visits=v.data??[];
  if(manager){const c=await supabase.rpc("list_supervision_candidates",{p_org:org,p_site:site.id,p_after:candidateAfter});if(c.error){if(c.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load candidates");}candidates=c.data??[];}
 }
 const base="/account/supervisions/visits?site="+(site?.id??"");
 return <AdminShell title="Visitas de supervisión" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/supervisions"+(site?"?site="+site.id:"")}>Historial de supervisiones</Link><Link className="nav-link" href={"/account/supervisions/findings"+(site?"?site="+site.id:"")}>Hallazgos y acciones correctivas</Link></nav>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Programar visita</h2>{candidates.length?<form className="form" action={planVisit}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/><label>Supervisor<select name="supervisor" required defaultValue=""><option value="" disabled>Seleccionar</option>{candidates.map(c=><option value={c.user_id} key={c.user_id}>{c.display_name??c.user_id}</option>)}</select></label><label>Inicio<input type="datetime-local" name="start" required/></label><label>Fin<input type="datetime-local" name="end" required/></label><label>Zona horaria<select name="zone" defaultValue="America/Tijuana">{SHIFT_ZONES.map(z=><option key={z}>{z}</option>)}</select></label><button>Programar</button></form>:<p className="muted">No hay supervisores disponibles en esta página.</p>}
 <nav className="section-nav">{candidateAfter&&<Link className="nav-link" href={base}>Primeros supervisores</Link>}{candidates.length===100&&<Link className="nav-link" href={base+"&candidateAfter="+candidates[99].user_id}>Más supervisores</Link>}</nav></section>}
 <section className="card"><h2>{manager?"Visitas de "+site.name:"Mis visitas en "+site.name}</h2><div className="shift-grid">{visits.map(v=><article className="shift-card" key={v.visit_id}><strong>{states[v.state]}</strong><p>{format(v.starts_at,v.time_zone)} — {format(v.ends_at,v.time_zone)} · {v.time_zone}</p>{manager&&<p>Supervisor: {v.display_name??v.supervisor_id}</p>}{v.completed_at&&<p>Finalizada: {format(v.completed_at,v.time_zone)}</p>}{v.report_id&&<p>Registro: {v.report_id}</p>}
 {manager&&["planned","active","overdue"].includes(v.state)&&<form className="form" action={cancelVisit}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="visit" value={v.visit_id}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmo la cancelación</label><button className="secondary">Cancelar visita</button></form>}
 {!manager&&["active","overdue"].includes(v.state)&&<details><summary>Completar supervisión</summary><form className="form" action={completeVisit}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="visit" value={v.visit_id}/><input type="hidden" name="request" value={randomUUID()}/>{Object.entries(items).map(([key,label])=><label key={key}>{label}<select name={key} required defaultValue=""><option value="" disabled>Seleccionar</option><option value="ok">Conforme</option><option value="issue">Observación</option><option value="not_checked">No revisado</option></select></label>)}<button>Completar visita</button></form></details>}
 </article>)}</div>{!visits.length&&<p className="muted">Sin visitas en esta página.</p>}<nav className="section-nav">{after&&<Link className="nav-link" href={base}>Primera página</Link>}{visits.length===100&&<Link className="nav-link" href={base+"&after="+visits[99].visit_id}>Siguiente página</Link>}</nav></section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
