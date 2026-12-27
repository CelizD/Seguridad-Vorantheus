import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {canViewMonitoring} from "../../../../../monitoring.mjs";
import {validDate,SHIFT_ZONES,canSuperviseShifts} from "../../../../../attendance.mjs";
import {AdminShell} from "../../../../components/admin-shell";
import {saveWeeklySlot} from "./actions";
export const dynamic="force-dynamic";
type Slot={slot_start:string;local_start:string;time_zone:string;weekday:number;hour_of_day:number;required_count:number|null;rule_source:string;scheduled_min:number;planned_gap:number|null};
const days=["Lunes","Martes","Miércoles","Jueves","Viernes","Sábado","Domingo"];
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;post?:string;from?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewMonitoring(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring");if(!m.data?.enabled)redirect("/account?status=forbidden");
 const q=await searchParams,today=new Date().toISOString().slice(0,10),from=validDate(q.from)?q.from!:today;
 const min=new Date(Date.parse(today)-7*86400000).toISOString().slice(0,10),max=new Date(Date.parse(today)+90*86400000).toISOString().slice(0,10);
 if(from<min||from>max)redirect("/account/monitoring/coverage/calendar");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const posts=site?await supabase.from("posts").select("id,name").eq("organization_id",selected.id).eq("site_id",site.id).order("name").order("id"):null;
 if(posts?.error)throw Error("Could not load posts");
 const post=q.post===undefined?posts?.data?.[0]:posts?.data?.find(p=>p.id===q.post);
 if(q.post!==undefined&&!post)redirect("/account?status=forbidden");
 let rows:Slot[]=[];
 if(site&&post){const r=await supabase.rpc("coverage_forecast",{p_org:selected.id,p_site:site.id,p_post:post.id,p_from:from});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load coverage forecast");}rows=r.data??[];}
 const gap=rows.filter(r=>r.planned_gap!==null&&r.planned_gap>0).length,unknown=rows.filter(r=>r.required_count===null).length;
 const groups=[...new Set(rows.map(r=>r.local_start.slice(0,10)))];
 const editable=["owner","admin"].includes(selected.role),locked=rows.some(r=>r.rule_source==="weekly"),zone=rows[0]?.time_zone??"UTC";
 const msg:Record<string,string>={saved:"Regla actualizada.",invalid:"Revisa la regla y zona horaria.",failed:"No se pudo guardar. Para cambiar la zona, elimina primero las reglas existentes.",selection:"Cambió la empresa seleccionada."};
 return <AdminShell title="Calendario de cobertura" description={selected.name+" · Próximos siete días"} email={user.email??""} back="/account/monitoring/coverage">
 {canSuperviseShifts(selected.role)&&<Link className="nav-link" href="/account/shifts/absences">Gestión de ausencias</Link>}
 <p className="notice">Proyección de turnos programados elegibles. Cada hora se evalúa con el mínimo de personal durante todo el bloque. Excluye ausencias activas sin marca oficial. No es asistencia real ni asigna suplentes automáticamente.</p>
 {typeof q.status==="string"&&Object.hasOwn(msg,q.status)&&<p className="notice" role="status">{msg[q.status]}</p>}
 {site&&<section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Cambiar instalación</button></form>
 {post&&<form className="shift-filters" method="get"><input type="hidden" name="site" value={site.id}/><label>Puesto<select name="post" defaultValue={post.id}>{(posts?.data??[]).map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label><label>Desde<input name="from" type="date" min={min} max={max} defaultValue={from} required/></label><button>Consultar</button></form>}</section>}
 {site&&post?<><section className="card"><h2>{post.name}</h2><p>Zona: {zone} · {gap} horas con faltante · {unknown} horas sin meta.</p><p>Regla semanal prevalece sobre meta constante. Una meta de cero indica que no se exige personal en esa hora.</p></section>
 {editable&&<section className="card"><h2>Regla semanal por hora</h2><form action={saveWeeklySlot} className="form">
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="post" value={post.id}/><input type="hidden" name="from" value={from}/>
 <label>Zona<select name="zone" defaultValue={zone}>{(locked?[zone]:SHIFT_ZONES).map(z=><option key={z} value={z}>{z}</option>)}</select></label>
 <label>Día<select name="day">{days.map((d,i)=><option key={d} value={i+1}>{d}</option>)}</select></label>
 <label>Hora inicial (bloque de una hora)<select name="hour">{Array.from({length:24},(_,i)=><option key={i} value={i}>{String(i).padStart(2,"0")}:00</option>)}</select></label>
 <label>Dotación requerida<input type="number" name="required" min={0} max={1000} defaultValue={1}/></label>
 <button name="operation" value="set">Guardar regla</button><button className="secondary" name="operation" value="remove">Quitar regla de esa hora</button>
 </form><p className="muted">Para cambiar zona hay que quitar todas las reglas existentes.</p></section>}
 {groups.map(day=><section className="card" key={day}><h2>{day}</h2><div className="shift-grid">{rows.filter(r=>r.local_start.startsWith(day)).map(r=><div className="shift-card" key={r.slot_start}><div className="split-title"><strong>{r.local_start.slice(11,16)}</strong><span className={"state-pill "+(r.planned_gap===null?"neutral":r.planned_gap?"warning":"positive")}>{r.planned_gap===null?"Sin meta":r.planned_gap?"Faltan "+r.planned_gap:"Cubierto en plan"}</span></div><p className="muted">Meta: {r.required_count??"—"} · Mínimo programado: {r.scheduled_min} · {r.rule_source==="weekly"?"Semanal":r.rule_source==="base"?"Base":"Sin regla"}</p></div>)}</div></section>)}
 </>:<section className="card"><p>Sin puestos disponibles.</p></section>}
 {canSuperviseShifts(selected.role)&&<Link href="/account/shifts" prefetch={false}>Revisar turnos</Link>}
 </AdminShell>;
}
