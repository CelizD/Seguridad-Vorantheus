import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validEmergencySimulation,emergencyScenarioLabels,emergencyModeLabels,emergencyDocumentationLabels} from "../../../emergencies.mjs";
import type {EmergencySimulation} from "../../../emergencies.mjs";
import type {ShiftOption} from "../logbook/shared";
import {SimulationForm} from "./simulation-form";
export const dynamic="force-dynamic";
export const metadata={title:"Eventos simulados de emergencias | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});
 if(r.error)throw Error("Could not load shifts");
 const shifts=(r.data??[]) as ShiftOption[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift);
 if(q.shift!==undefined&&!shift)redirect("/guard");
 let rows:EmergencySimulation[]=[],enabled=false;
 if(shift){
  const [v,p]=await Promise.all([supabase.rpc("list_shift_emergency_simulated_events",{p_org:selected.id,p_shift:shift.shift_id}),supabase.rpc("can_record_emergency_simulation",{p_org:selected.id,p_shift:shift.shift_id})]);
  if(v.error?.code==="42501"||p.error?.code==="42501")redirect("/guard");
  if(v.error||p.error||typeof p.data!=="boolean"||!Array.isArray(v.data)||v.data.length>20||!v.data.every(validEmergencySimulation))throw Error("Could not load simulated events");
  rows=v.data;enabled=p.data;
 }
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main">
 <h1>Eventos simulados de emergencias</h1><p className="muted">{selected.name} · Requiere conexión</p><p className="notice">SOLO SIMULACIÓN. Esta herramienta no recibe emergencias reales ni solicita asistencia. No es un canal de respuesta.</p>
 {shifts.length>0&&<section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift?.shift_id??""} required>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar turno</button></form></section>}
 {!shift?<p>No tienes turno abierto con entrada confirmada.</p>:<>
 <SimulationForm key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id} request={randomUUID()} enabled={enabled}/>
 <h2>Mis últimos eventos simulados de este turno (hasta 20)</h2>
 {!rows.length?<p className="muted">Sin registros.</p>:rows.map(v=><article className="card instruction-card" key={v.event_id}><h3>{emergencyScenarioLabels[v.scenario_kind]} · {emergencyModeLabels[v.exercise_mode]}</h3><p>{emergencyDocumentationLabels[v.documentation_kind]}</p><small>{new Date(v.recorded_at).toISOString().replace("T"," ").slice(0,19)} UTC · {v.event_id}</small></article>)}
 </>}
 </div></main>;
}
