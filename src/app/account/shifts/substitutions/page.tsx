import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canManageShifts,canSuperviseShifts} from "../../../../attendance.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {requestSubstitution,decideSubstitution} from "./actions";
export const dynamic="force-dynamic";
type Times={starts_at:string;ends_at:string;time_zone:string};
type Shift=Times&{shift_id:string;display_name:string;post_name:string;pending:boolean};
type Person={user_id:string;display_name:string;employee_number:string};
type Request=Times&{request_id:string;original_name:string;replacement_name:string;post_name:string;reason:string;status:string};
const labels:Record<string,string>={absence:"Ausencia prevista",availability:"Disponibilidad",operational:"Necesidad operativa",pending:"Pendiente",approved:"Aprobada",rejected:"Rechazada"};
const messages:Record<string,string>={requested:"Solicitud registrada. El turno no ha cambiado.",approved:"Sustitución aprobada.",rejected:"Solicitud rechazada.",failed:"No se pudo completar. Revisa la disponibilidad y el estado actual del turno.",selection:"Cambió la empresa seleccionada.",invalid:"Revisa la selección."};
function time(r:Times){const fmt=new Intl.DateTimeFormat("es-MX",{dateStyle:"short",timeStyle:"short",timeZone:r.time_zone});return fmt.format(new Date(r.starts_at))+" – "+fmt.format(new Date(r.ends_at))+" ("+r.time_zone+")";}
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;shift?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canSuperviseShifts(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=canManageShifts(selected.role),q=await searchParams;
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let shifts:Shift[]=[],history:Request[]=[],people:Person[]=[];
 if(site){
 const [s,h]=await Promise.all([supabase.rpc("list_substitution_shifts",{p_org:org,p_site:site.id}),supabase.rpc("list_shift_substitutions",{p_org:org,p_site:site.id})]);
 if(s.error||h.error){if(s.error?.code==="42501"||h.error?.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load substitutions");}
 shifts=s.data??[];history=h.data??[];
 }
 const shift=shifts.find(s=>s.shift_id===q.shift&&!s.pending);
 if(shift){const r=await supabase.rpc("substitution_candidates",{p_org:org,p_shift:shift.shift_id});if(r.error)throw Error("Could not load candidates");people=r.data??[];}
 return <AdminShell title="Sustituciones de turno" description={selected.name} email={user.email??""} back="/account/shifts">
 <nav className="section-nav"><Link className="nav-link" href="/account/shifts/absences">Ausencias</Link><Link className="nav-link" href="/account/monitoring/coverage/calendar">Calendario de cobertura</Link></nav>
 <p className="notice">Solo turnos futuros sin marcas, operaciones de asistencia ni relevos vinculados. La disponibilidad significa asignación vigente y ausencia de solapamientos; confirma descansos y aceptación del guardia antes de aprobar.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Cambiar instalación</button></form>
 <h2>Turnos futuros</h2><p className="muted">Primeros 100 turnos elegibles por fecha.</p>
 <div className="shift-grid">{shifts.map(s=><div className="shift-card" key={s.shift_id}><strong>{s.display_name} · {s.post_name}</strong><p>{time(s)}</p>{s.pending?<span className="state-pill warning">Solicitud pendiente</span>:<Link className="nav-link" href={"/account/shifts/substitutions?site="+site.id+"&shift="+s.shift_id}>Buscar sustituto</Link>}</div>)}</div>
 {!shifts.length&&<p>No hay turnos elegibles.</p>}</section>
 {shift&&<section className="card"><h2>Proponer sustituto: {shift.display_name}</h2><p>{shift.post_name} · {time(shift)}</p>{people.length?<form action={requestSubstitution} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="shift" value={shift.shift_id}/><label>Colaborador disponible (hasta 100)<select name="replacement" required defaultValue=""><option value="">Seleccionar</option>{people.map(p=><option key={p.user_id} value={p.user_id}>{p.display_name} · {p.employee_number}</option>)}</select></label><label>Motivo<select name="reason">{["absence","availability","operational"].map(r=><option key={r} value={r}>{labels[r]}</option>)}</select></label><button>Solicitar sustitución</button></form>:<p>No hay colaboradores disponibles con asignación vigente al puesto.</p>}</section>}
 <section className="card"><h2>Solicitudes de sustitución</h2><p className="muted">Hasta 100 solicitudes, pendientes primero.</p><div className="shift-grid">{history.map(r=><div className="shift-card" key={r.request_id}><strong>{r.original_name} → {r.replacement_name}</strong><p>{r.post_name} · {time(r)}</p><p>{labels[r.reason]} · {labels[r.status]}</p>{manager&&r.status==="pending"&&<form action={decideSubstitution} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={r.request_id}/><button name="decision" value="approve">Aprobar y sustituir</button><button className="secondary" name="decision" value="reject">Rechazar</button></form>}</div>)}</div>{!history.length&&<p>No hay solicitudes.</p>}</section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
