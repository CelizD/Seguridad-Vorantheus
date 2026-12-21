import Link from "next/link";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES} from "../../../../attendance.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {createFinding,transitionFinding} from "./actions";
export const dynamic="force-dynamic";
type Candidate={user_id:string;display_name:string|null};
type Source={report_id:string;created_at:string;issue_items:string[]};
type Finding={finding_id:string;report_id:string;item:string;severity:string;description:string;created_at:string;state:string;responsible_id:string|null;responsible_name:string|null;action_description:string|null;due_at:string|null;due_zone:string|null;updated_at:string;last_note:string|null;overdue:boolean;revision:number};
const items:Record<string,string>={presence:"Presencia del personal",uniform:"Uniforme",logbook:"Bitácora",equipment:"Equipo",site_condition:"Condiciones de la instalación"};
const severity:Record<string,string>={low:"Baja",medium:"Media",high:"Alta"};
const states:Record<string,string>={open:"Abierto",assigned:"En corrección",submitted:"Pendiente de verificación",closed:"Cerrado"};
const messages:Record<string,string>={created:"Hallazgo registrado.",updated:"Acción registrada.",invalid:"Revisa la descripción, la fecha y el responsable.",duplicate:"Ya existe un hallazgo para ese punto.",state:"El estado del hallazgo cambió. Consulta su situación actual.",failed:"No se pudo completar la operación.",selection:"Cambió la empresa seleccionada."};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
function Hidden({org,site,finding,action,revision}:{org:string;site:string;finding:string;action:string;revision:number}){
 return <><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="finding" value={finding}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="action" value={action}/><input type="hidden" name="revision" value={revision}/></>;
}
export default async function FindingsPage({searchParams}:{searchParams:Promise<{site?:string;after?:string;candidateAfter?:string;report?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams,org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","supervision").maybeSingle();
 if(m.error)throw Error("Could not verify module");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const after=typeof q.after==="string"&&isUuid(q.after)?q.after:null,candidateAfter=typeof q.candidateAfter==="string"&&isUuid(q.candidateAfter)?q.candidateAfter:null;
 let rows:Finding[]=[],candidates:Candidate[]=[],source:Source|null=null;
 if(site){
  const r=await supabase.rpc("list_supervision_findings",{p_org:org,p_site:site.id,p_after:after});
  if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");if(r.error.code==="22023")redirect("/account/supervisions/findings?site="+site.id);throw Error("Could not load findings");}rows=r.data??[];
  if(manager){const c=await supabase.rpc("list_supervision_candidates",{p_org:org,p_site:site.id,p_after:candidateAfter});if(c.error){if(c.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load candidates");}candidates=c.data??[];}
  if(typeof q.report==="string"&&isUuid(q.report)){
   const r=await supabase.rpc("get_supervision_finding_source",{p_org:org,p_site:site.id,p_report:q.report});
   if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load report");}source=r.data?.[0]??null;
  }
 }
 const base="/account/supervisions/findings?site="+(site?.id??"");
 return <AdminShell title="Hallazgos y acciones correctivas" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/supervisions"+(site?"?site="+site.id:"")}>Historial de supervisiones</Link><Link className="nav-link" href={"/account/supervisions/visits"+(site?"?site="+site.id:"")}>Visitas</Link></nav>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 {source&&<section className="card"><h2>Registrar hallazgo</h2><p>Supervisión del {format(source.created_at,"UTC")} UTC</p>{source.issue_items.length?<form className="form" action={createFinding}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="report" value={source.report_id}/><label>Punto observado<select name="item" required defaultValue=""><option value="" disabled>Seleccionar</option>{source.issue_items.map(i=><option key={i} value={i}>{items[i]}</option>)}</select></label><label>Prioridad<select name="severity" required defaultValue=""><option value="" disabled>Seleccionar</option>{Object.entries(severity).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label>Descripción<input name="description" required maxLength={500}/></label><p className="muted">No incluyas datos personales ni información médica.</p><button>Registrar hallazgo</button></form>:<p>La supervisión no tiene puntos observados.</p>}</section>}
 <section className="card"><h2>{manager?"Hallazgos de "+site.name:"Mis hallazgos y correcciones"}</h2>{manager&&<nav className="section-nav">{candidateAfter&&<Link className="nav-link" href={base}>Primeros responsables</Link>}{candidates.length===100&&<Link className="nav-link" href={base+"&candidateAfter="+candidates[99].user_id}>Más responsables</Link>}</nav>}<div className="shift-grid">{rows.map(f=><article className="shift-card" key={f.finding_id}><strong>{items[f.item]} · Prioridad {severity[f.severity]}</strong><p>{states[f.state]}{f.overdue?" · Vencida":""}</p><p>{f.description}</p><p>Supervisión: {f.report_id}</p><Link className="nav-link" href={"/account/supervisions/findings/detail?site="+site.id+"&finding="+f.finding_id}>Evidencias e historial</Link>
 {f.responsible_id&&<><p>Responsable: {f.responsible_name??f.responsible_id}</p><p>Acción: {f.action_description}</p>{f.due_at&&f.due_zone&&<p>Fecha límite: {format(f.due_at,f.due_zone)} · {f.due_zone}</p>}<p>Última nota: {f.last_note}</p></>}
 {manager&&["open","assigned"].includes(f.state)&&candidates.length>0&&<details><summary>{f.state==="open"?"Asignar acción":"Reasignar acción"}</summary><form className="form" action={transitionFinding}><Hidden org={org} site={site.id} finding={f.finding_id} revision={f.revision} action="assign"/><label>Responsable<select name="responsible" required defaultValue=""><option value="" disabled>Seleccionar</option>{candidates.map(c=><option key={c.user_id} value={c.user_id}>{c.display_name??c.user_id}</option>)}</select></label><label>Acción correctiva<input name="note" required maxLength={500}/></label><label>Fecha límite<input name="due" type="datetime-local" required/></label><label>Zona horaria<select name="zone" defaultValue="America/Tijuana">{SHIFT_ZONES.map(z=><option key={z}>{z}</option>)}</select></label><button>Asignar</button></form></details>}
 {!manager&&f.state==="assigned"&&f.responsible_id===user.id&&<form className="form" action={transitionFinding}><Hidden org={org} site={site.id} finding={f.finding_id} revision={f.revision} action="submit"/><label>Resultado de la corrección<input name="note" required maxLength={500}/></label><button>Enviar a verificación</button></form>}
 {manager&&f.state==="submitted"&&<form className="form" action={transitionFinding}><Hidden org={org} site={site.id} finding={f.finding_id} revision={f.revision} action="verify"/><label>Resultado de verificación<input name="note" required maxLength={500}/></label><button>Verificar y cerrar</button></form>}
 {manager&&["submitted","closed"].includes(f.state)&&<form className="form" action={transitionFinding}><Hidden org={org} site={site.id} finding={f.finding_id} revision={f.revision} action="reopen"/><label>Motivo de reapertura<input name="note" required maxLength={500}/></label><button className="secondary">Reabrir</button></form>}
 </article>)}</div>{!rows.length&&<p className="muted">Sin hallazgos en esta página. Selecciona un registro observado desde el historial de supervisiones para crear uno.</p>}{manager&&!candidates.length&&<p className="muted">No hay responsables disponibles en esta página.</p>}<nav className="section-nav">{after&&<Link className="nav-link" href={base}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={base+"&after="+rows[99].finding_id}>Siguiente página</Link>}</nav></section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
