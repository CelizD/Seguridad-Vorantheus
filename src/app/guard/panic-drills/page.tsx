import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {DrillForm} from "./form";
export const dynamic="force-dynamic";
export const metadata={title:"Simulacros de pánico | Seguridad Vorantheus"};
type Shift={shift_id:string;site_name:string;post_name:string};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","panic_drills").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});if(r.error)throw Error("Could not load shifts");
 const shifts:Shift[]=r.data??[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift);
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main"><h1>Simulacros de pánico</h1><p className="notice" role="note">Sólo entrenamiento. Esta pantalla no solicita ayuda ni envía alertas. Ante una emergencia sigue el protocolo aprobado de tu instalación.</p><p className="muted">{selected.name} · Requiere conexión · Un ejercicio por turno</p>
 {shifts.length>0&&<section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift?.shift_id??""} required><option value="" disabled>Seleccionar</option>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button className="secondary">Seleccionar turno</button></form></section>}
 {shift?<DrillForm key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id} request={randomUUID()}/>:<p className="muted">No hay un turno seleccionado y confirmado.</p>}</div></main>;
}
