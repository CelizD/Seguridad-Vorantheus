import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canViewMonitoring} from "../../../../monitoring.mjs";
import {statisticsDays,statisticsTotals,percent,type StatisticsDay} from "../../../../monitoring-statistics.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
type Alerts={late_entry:number;checkout_pending:number;attendance_review:number;high_incidents:number;patrol_start_due:number};
type Snapshot={as_of:string;from_day:string;to_day:string;alerts:Alerts;daily:StatisticsDay[]};
const labels:[keyof Alerts,string,string][]=[
 ["high_incidents","Incidentes de gravedad alta","Abiertos o en revisión"],
 ["late_entry","Entradas atrasadas","Turno vigente sin entrada después de tolerancia"],
 ["checkout_pending","Salidas pendientes","Turno vencido con entrada y sin salida"],
 ["attendance_review","Marcas por revisar","Operaciones pendientes de revisión"],
 ["patrol_start_due","Rondines por iniciar","Ruta habilitada, vencida más de 10 min, sin otro rondín activo"]
];
const pct=(n:number,d:number)=>{const p=percent(n,d);return p===null?"Sin datos":p.toLocaleString("es-MX")+" %";};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;days?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewMonitoring(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
 if(m.error)throw Error("Could not check monitoring configuration");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const q=await searchParams,days=statisticsDays(q.days),sites=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let snap:Snapshot|null=null;
 if(site){const r=await supabase.rpc("monitoring_statistics",{p_org:selected.id,p_site:site.id,p_days:days});if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load statistics");}snap=r.data;}
 const totals=snap?statisticsTotals(snap.daily):null;
 return <AdminShell title="Alertas y estadísticas" description={selected.name+" · Por instalación"} email={user.email??""} back="/account/monitoring">
 {!site?<section className="card"><p>Sin instalaciones disponibles.</p></section>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Período UTC<select name="days" defaultValue={days}><option value="7">7 días</option><option value="30">30 días</option></select></label><button>Actualizar consulta</button></form></section>
 {snap&&totals&&<>
 <p className="notice">Corte: {new Date(snap.as_of).toISOString().replace("T"," ").slice(0,19)} UTC. Alertas calculadas al consultar, no notificaciones de emergencia. Los registros offline pendientes no representan presencia confirmada.</p>
 <h2>Alertas actuales</h2><div className="shift-grid">{labels.map(([k,label,detail])=><section className="card shift-card" key={k}><div className="split-title"><h3>{label}</h3><span className={"state-pill "+(snap.alerts[k]>0?"warning":"neutral")}>{snap.alerts[k]}</span></div><p className="muted">{detail}</p></section>)}</div>
 <h2>Estadísticas · {snap.from_day} a {snap.to_day} UTC</h2>
 <p className="muted">Agrupadas por fecha de inicio del turno/rondín o de reporte del incidente. Hoy es parcial; no se cuentan turnos que todavía no comienzan. Un rondín en curso no se cuenta en la tasa de terminados.</p>
 <div className="shift-grid">
 <section className="card shift-card"><h3>Entradas confirmadas</h3><strong>{pct(totals.confirmed,totals.scheduled)}</strong><p>{totals.confirmed} de {totals.scheduled} turnos programados iniciados.</p><p>{totals.late_confirmed} entradas con retardo · {totals.absent} turnos vencidos sin entrada</p></section>
 <section className="card shift-card"><h3>Rondines completados</h3><strong>{pct(totals.patrol_completed,totals.patrol_completed+totals.patrol_incomplete)}</strong><p>{totals.patrol_completed} completados · {totals.patrol_incomplete} incompletos · {totals.patrol_in_progress} en curso</p></section>
 <section className="card shift-card"><h3>Incidentes reportados</h3><strong>{totals.incidents_reported}</strong><p>Durante el período seleccionado.</p></section></div>
 <section className="card"><h2>Detalle por día</h2><div style={{overflowX:"auto"}}><table style={{width:"100%",borderCollapse:"collapse",textAlign:"right"}}><thead><tr>{["Fecha UTC","Turnos","Entradas","Retardos","Sin entrada al vencer","Rondines completos","Incompletos","En curso","Incidentes"].map(x=><th scope="col" key={x} style={{padding:8,minWidth:94}}>{x}</th>)}</tr></thead><tbody>{snap.daily.map(r=><tr key={r.day}>{[r.day,r.scheduled,r.confirmed,r.late_confirmed,r.absent,r.patrol_completed,r.patrol_incomplete,r.patrol_in_progress,r.incidents_reported].map((x,i)=><td key={i} style={{padding:8,borderTop:"1px solid #8294a333"}}>{x}</td>)}</tr>)}</tbody></table></div></section>
 </>}
 </>}
 </AdminShell>;
}
