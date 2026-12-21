import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canManageShifts,canSuperviseShifts,validDate} from "../../../../attendance.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {recordAbsence,withdrawAbsence} from "./actions";
export const dynamic="force-dynamic";
type Absence={shift_id:string;absence_id:string|null;display_name:string;post_name:string;starts_at:string;ends_at:string;time_zone:string;category:string|null;state:string;can_record:boolean;can_substitute:boolean;total_absences:number;total_unexcused:number;total_open:number;total_conflicts:number;total_replaced:number};
const categories:Record<string,string>={unexcused:"Falta sin justificar (turno terminado)",leave:"Permiso",incapacity:"Incapacidad (sin detalles médicos)",other:"Otra ausencia"};
const states:Record<string,string>={none:"Sin declaración",open:"Ausencia registrada",conflict:"Revisar asistencia / relevo",replaced:"Sustitución programada",cancelled:"Turno cancelado",withdrawn:"Declaración retirada"};
const messages:Record<string,string>={recorded:"Ausencia registrada. No se modificaron las marcas de asistencia.",withdrawn:"Declaración retirada; se conserva el historial.",invalid:"Revisa la selección.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo completar. Revisa el estado del turno y las marcas pendientes."};
function time(r:Absence){const fmt=new Intl.DateTimeFormat("es-MX",{dateStyle:"short",timeStyle:"short",timeZone:r.time_zone});return fmt.format(new Date(r.starts_at))+" – "+fmt.format(new Date(r.ends_at))+" ("+r.time_zone+")";}
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;to?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canSuperviseShifts(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=canManageShifts(selected.role),q=await searchParams;
 const today=new Date().toISOString().slice(0,10),date=(days:number)=>new Date(Date.parse(today)+days*86400000).toISOString().slice(0,10);
 const from=validDate(q.from)?q.from!:date(-7),to=validDate(q.to)?q.to!:date(7);
 if(from<date(-90)||to>date(180)||from>to||Date.parse(to)-Date.parse(from)>30*86400000)redirect("/account/shifts/absences");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:Absence[]=[];
 if(site){const r=await supabase.rpc("list_shift_absences",{p_org:org,p_site:site.id,p_from:from,p_to:to});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load absences");}rows=r.data??[];}
 const totals=rows[0];
 return <AdminShell title="Ausencias de turno" description={selected.name} email={user.email??""} back="/account/shifts">
 <nav className="section-nav"><Link className="nav-link" href="/account/shifts/substitutions">Sustituciones</Link><Link className="nav-link" href="/account/monitoring/coverage/calendar">Calendario de cobertura</Link><Link className="nav-link" href="/account/shifts/sync">Revisión de asistencia</Link></nav>
 <p className="notice">La declaración administrativa no reemplaza la asistencia ni certifica una falta. No se almacenan diagnósticos ni documentos médicos. Confirma el motivo antes de registrar.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Desde (UTC)<input type="date" name="from" min={date(-90)} max={date(180)} defaultValue={from} required/></label><label>Hasta (UTC, máximo 31 días)<input type="date" name="to" min={date(-90)} max={date(180)} defaultValue={to} required/></label><button>Consultar</button></form>
 <h2>Resumen del periodo</h2><div className="shift-grid">{[["Declaraciones activas",totals?.total_absences],["Faltas sin justificar (declaradas)",totals?.total_unexcused],["Sin sustitución registrada",totals?.total_open],["Conflictos por revisar",totals?.total_conflicts],["Con sustitución programada",totals?.total_replaced]].map(([name,n])=><div className="shift-card" key={name}><strong>{n??0}</strong><p>{name}</p></div>)}</div>
 {(totals?.total_open??0)>0&&<p className="notice" role="status">Hay ausencias sin sustitución registrada. Consulta el calendario para verificar faltantes por puesto.</p>}
 {(totals?.total_conflicts??0)>0&&<p className="notice">Hay declaraciones con evidencia posterior de asistencia o relevo. Revisa antes de tomar decisiones.</p>}</section>
 <section className="card"><h2>Turnos y declaraciones</h2><p className="muted">Hasta 200 resultados, con ausencias abiertas y conflictos primero. Los totales abarcan todo el periodo. La fecha del turno se filtra en UTC.</p>
 <div className="shift-grid">{rows.map(r=><div className="shift-card" key={r.shift_id}><strong>{r.display_name} · {r.post_name}</strong><p>{time(r)}</p><p>{states[r.state]}{r.category?" · "+categories[r.category]:""}</p>
 {r.can_record&&<form className="form" action={recordAbsence}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="from" value={from}/><input type="hidden" name="to" value={to}/><input type="hidden" name="shift" value={r.shift_id}/><label>Motivo<select name="category" required defaultValue=""><option value="">Seleccionar</option>{Object.keys(categories).filter(c=>c!=="unexcused"||Date.parse(r.ends_at)<=Date.now()).map(c=><option value={c} key={c}>{categories[c]}</option>)}</select></label><button>Registrar ausencia</button></form>}
 {r.state==="open"&&r.can_substitute&&<Link className="nav-link" href={"/account/shifts/substitutions?site="+site.id+"&shift="+r.shift_id}>Buscar sustituto</Link>}
 {manager&&r.absence_id&&r.state!=="withdrawn"&&<form className="form" action={withdrawAbsence}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="from" value={from}/><input type="hidden" name="to" value={to}/><input type="hidden" name="absence" value={r.absence_id}/><button className="secondary">Retirar declaración</button></form>}
 </div>)}</div>{!rows.length&&<p>Sin turnos en el periodo.</p>}</section></>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
