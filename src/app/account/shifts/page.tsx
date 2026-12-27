import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../lib/config";
import { loadContext } from "../../../lib/context";
import { canSuperviseShifts,canManageShifts,SHIFT_ZONES } from "../../../attendance.mjs";
import { AdminShell } from "../../components/admin-shell";
import { scheduleShift } from "./actions";
import { resolveRange,ShiftFilters,ShiftList,type Shift } from "./shared";
export const dynamic="force-dynamic";
const messages:Record<string,string>={scheduled:"Turno programado.",cancelled:"Turno cancelado.",invalid:"Revisa fechas, zona horaria, tolerancia y asignación.",overlap:"El colaborador ya tiene un turno que se superpone.",failed:"No se pudo completar. Revisa el horario, la asignación y la vigencia del personal.",selection:"Cambió la empresa seleccionada. Vuelve a intentarlo."};
type Person={user_id:string;display_name:string|null;employee_number:string|null;status:string};
type Post={id:string;site_id:string;name:string};
type Assignment={user_id:string;post_id:string};
export default async function ShiftsPage({searchParams}:{searchParams:Promise<{from?:string;to?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canSuperviseShifts(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,range=resolveRange(query),manager=canManageShifts(selected.role),org=selected.id;
 const monitoring=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","monitoring").maybeSingle();
 const coverageEnabled=!monitoring.error&&monitoring.data?.enabled===true;
 const res=await supabase.rpc("list_work_shifts",{p_org:org,p_from:range.from,p_to:range.to,p_own:false});
 if(res.error)throw new Error("Could not load shifts");
 const rows:Shift[]=res.data??[];
 let options:{value:string;label:string}[]=[];
 if(manager){
  const [people,posts,sites,assignments]=await Promise.all([supabase.rpc("list_personnel",{p_org:org}),supabase.from("posts").select("id,site_id,name").eq("organization_id",org),supabase.from("sites").select("id,name").eq("organization_id",org),supabase.rpc("list_personnel_posts",{p_org:org})]);
  if([people,posts,sites,assignments].some(x=>x.error))throw new Error("Could not load shift assignments");
  const pmap=new Map((people.data as Person[]??[]).filter(p=>p.status==="active"&&p.employee_number).map(p=>[p.user_id,p]));
  const postmap=new Map((posts.data as Post[]??[]).map(p=>[p.id,p])),sitemap=new Map((sites.data??[]).map(s=>[s.id,s.name]));
  options=(assignments.data as Assignment[]??[]).flatMap(a=>{const person=pmap.get(a.user_id),post=postmap.get(a.post_id);return person&&post?[{value:person.user_id+":"+post.id,label:person.display_name+" ("+person.employee_number+") · "+sitemap.get(post.site_id)+" / "+post.name}]:[];}).sort((a,b)=>a.label.localeCompare(b.label,"es"));
 }
 const status=typeof query.status==="string"&&Object.hasOwn(messages,query.status)?messages[query.status]:null;
 return <AdminShell title="Turnos y asistencia" description={selected.name} email={user.email??""}>
  <nav className="section-nav">{manager?<><Link className="nav-link" href="/account/personnel" prefetch={false}>Personal y puestos</Link><Link className="nav-link" href="/account/shifts/locations" prefetch={false}>Ubicación de instalaciones</Link></>:<Link className="nav-link" href="/account/shifts/mine" prefetch={false}>Mis turnos</Link>}{coverageEnabled&&<><Link className="nav-link" href="/account/shifts/absences" prefetch={false}>Ausencias</Link><Link className="nav-link" href="/account/shifts/substitutions" prefetch={false}>Sustituciones</Link></>}<Link className="nav-link" href="/account/shifts/sync" prefetch={false}>Revisión y conflictos</Link></nav>
  <p className="muted">Los estados se basan en marcas oficiales; consulta Revisiones y conflictos antes de interpretar un turno sin entrada.</p>
  {status&&<p className="notice" role="status">{status}</p>}
  {manager&&<section className="card section-card"><h2>Programar turno</h2><p className="muted">Elige una asignación vigente. Para un turno nocturno, selecciona la fecha del día siguiente en la salida. Las fechas se interpretan en la zona elegida.</p>
   {!options.length?<p className="notice">Primero crea un expediente y asigna al colaborador a una instalación y un puesto.</p>:<form className="form shift-create" action={scheduleShift}>
    <input type="hidden" name="organization" value={org}/><input type="hidden" name="from" value={range.from}/><input type="hidden" name="to" value={range.to}/>
    <label className="span-two">Colaborador / puesto<select name="assignment" required defaultValue=""><option value="">Seleccionar</option>{options.map(o=><option key={o.value} value={o.value}>{o.label}</option>)}</select></label>
    <label>Inicio local<input name="start" type="datetime-local" required/></label><label>Fin local<input name="end" type="datetime-local" required/></label>
    <label>Zona horaria<select name="zone" defaultValue="America/Tijuana">{SHIFT_ZONES.map(z=><option key={z}>{z}</option>)}</select></label>
    <label>Tolerancia (min)<input type="number" name="grace" min={0} max={60} defaultValue={10} required/></label>
    <button className="span-two">Programar turno</button>
   </form>}
  </section>}
  <ShiftFilters range={range} action="/account/shifts"/>
  <ShiftList rows={rows} org={org} actor={user.id} own={false} manager={manager} range={range}/>
 </AdminShell>;
}
