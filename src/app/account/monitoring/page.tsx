import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canViewMonitoring,monitoringPage,MONITORING_PAGE_SIZE} from "../../../monitoring.mjs";
import {AdminShell} from "../../components/admin-shell";
export const dynamic="force-dynamic";
type Snapshot={post_id:string;post_name:string;as_of:string;scheduled_now:number;confirmed_on_shift:number;awaiting_entry:number;late_entry:number;checkout_pending:number;active_patrols:number;open_incidents:number;present_visitors:number|null};
const measures: [keyof Pick<Snapshot,"scheduled_now"|"confirmed_on_shift"|"awaiting_entry"|"late_entry"|"checkout_pending"|"active_patrols"|"open_incidents"|"present_visitors">,string][]=[
 ["scheduled_now","Turnos programados ahora"],["confirmed_on_shift","Entradas confirmadas vigentes"],["awaiting_entry","Entradas en tolerancia"],["late_entry","Entradas atrasadas"],["checkout_pending","Salidas pendientes"],["active_patrols","Rondines en curso"],["open_incidents","Incidentes sin resolver"],["present_visitors","Visitantes presentes"]
];
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewMonitoring(selected.role))redirect("/account?status=forbidden");
 const module=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","monitoring").maybeSingle();
 if(module.error)throw Error("Could not check monitoring configuration");
 if(!module.data?.enabled)redirect("/account?status=forbidden");
 const q=await searchParams,page=monitoringPage(q.page);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(error)throw Error("Could not load sites");
 const site=q.site===undefined?sites?.[0]:(sites??[]).find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:Snapshot[]=[];
 if(site){
  const result=await supabase.rpc("monitoring_overview",{p_org:selected.id,p_site:site.id,p_offset:(page-1)*MONITORING_PAGE_SIZE});
  if(result.error){if(result.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load monitoring snapshot");}
  rows=result.data??[];
 }
 const href=(n:number)=>"/account/monitoring?"+new URLSearchParams({site:site?.id??"",page:String(n)});
 const visible=rows.slice(0,MONITORING_PAGE_SIZE);
 return <AdminShell title="Centro de monitoreo" description={selected.name+" · Estado operativo por instalación"} email={user.email??""}>
  <p className="notice" role="status">Datos confirmados al consultar. No indican ubicación en vivo ni garantizan presencia física; las capturas offline aún no sincronizadas no se incluyen.</p>
  {!site?<section className="card"><h2>Sin instalaciones disponibles</h2></section>:<>
  <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Actualizar consulta</button></form>
   <Link className="nav-link" href={"/account/monitoring/locations?"+new URLSearchParams({site:site.id})} prefetch={false}>Ver últimas ubicaciones</Link>
   <Link className="nav-link" href={"/account/monitoring/statistics?"+new URLSearchParams({site:site.id})} prefetch={false}>Alertas y estadísticas</Link>
   <Link className="nav-link" href={"/account/monitoring/coverage?"+new URLSearchParams({site:site.id})} prefetch={false}>Cobertura de puestos</Link>
   {rows[0]&&<p className="muted">Corte: {new Date(rows[0].as_of).toISOString().replace("T"," ").slice(0,19)} UTC</p>}
  </section>
  <div className="shift-grid">{visible.map(row=><section className="card shift-card" key={row.post_id}>
   <div className="split-title"><h2>{row.post_name}</h2><span className={"state-pill "+(row.late_entry||row.checkout_pending?"warning":"neutral")}>{row.late_entry||row.checkout_pending?"Revisar asistencia":"Estado registrado"}</span></div>
   <div className="shift-attendance">{measures.map(([key,label])=><div key={key}><small>{label}</small><strong>{row[key]===null?"Desactivado":row[key]}</strong></div>)}</div>
  </section>)}</div>
  {!visible.length&&<section className="card"><p>Sin puestos en esta página.</p></section>}
  <nav className="instruction-pagination" aria-label="Paginación">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>MONITORING_PAGE_SIZE&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
  </>}
 </AdminShell>;
}
