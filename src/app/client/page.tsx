import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../lib/config";
import {requireIdentity} from "../../lib/context";
import {monitoringPage,MONITORING_PAGE_SIZE} from "../../monitoring.mjs";
import {logout} from "../actions";
export const dynamic="force-dynamic";
type Portal={grant_id:string;organization_name:string;client_name:string};
type Summary={site_id:string;site_name:string;as_of:string;posts:number;scheduled_now:number;confirmed_now:number;completed_patrols_24h:number;incomplete_patrols_24h:number;open_incidents:number;present_visitors:number|null};
const measures:[keyof Pick<Summary,"posts"|"scheduled_now"|"confirmed_now"|"completed_patrols_24h"|"incomplete_patrols_24h"|"open_incidents"|"present_visitors">,string][]=[
 ["posts","Puestos registrados"],["scheduled_now","Turnos programados ahora"],["confirmed_now","Turnos con entrada confirmada"],["completed_patrols_24h","Rondines completados (iniciados últimas 24 h)"],["incomplete_patrols_24h","Rondines incompletos (iniciados últimas 24 h)"],["open_incidents","Incidentes sin resolver"],["present_visitors","Visitantes presentes"]
];
export default async function Page({searchParams}:{searchParams:Promise<{grant?:string;portals?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user}=await requireIdentity(),q=await searchParams;
 const portalsPage=monitoringPage(q.portals),page=monitoringPage(q.page);
 const result=await supabase.rpc("my_client_portals",{p_offset:(portalsPage-1)*MONITORING_PAGE_SIZE});
 if(result.error)throw Error("Could not load portals");
 const portals:Portal[]=result.data??[],visible=portals.slice(0,MONITORING_PAGE_SIZE);
 const selected=q.grant===undefined?visible[0]:visible.find(x=>x.grant_id===q.grant);
 let rows:Summary[]=[],unavailable=false;
 if(selected){const r=await supabase.rpc("client_portal_overview",{p_grant:selected.grant_id,p_offset:(page-1)*MONITORING_PAGE_SIZE});
 if(r.error?.code==="42501")unavailable=true;else if(r.error)throw Error("Could not load client overview");else rows=r.data??[];}
 const href=(n:number)=>"/client?"+new URLSearchParams({grant:selected?.grant_id??"",portals:String(portalsPage),page:String(n)});
 return <main className="account-shell"><header className="topbar"><div className="brand"><span className="brand-mark">V</span><span>Seguridad Vorantheus · Clientes</span></div><div className="account-user"><Link href="/account" className="nav-link">Mi cuenta</Link><span>{user.email}</span><form action={logout}><button className="secondary">Cerrar sesión</button></form></div></header>
 <div className="account-content"><div className="heading"><h1>Portal del cliente</h1><p className="muted">Consulta privada de tu servicio de seguridad.</p></div>
 {!visible.length?<section className="card"><h2>Sin accesos activos en esta página</h2><p>Solicita autorización al propietario de tu empresa de seguridad.</p></section>:<section className="card"><form className="shift-filters" method="get"><input type="hidden" name="portals" value={portalsPage}/><label>Servicio contratado<select name="grant" defaultValue={selected?.grant_id??visible[0].grant_id}>{visible.map(x=><option key={x.grant_id} value={x.grant_id}>{x.organization_name} · {x.client_name}</option>)}</select></label><button>Consultar</button></form></section>}
 <nav className="instruction-pagination" aria-label="Servicios">{portalsPage>1&&<Link href={"/client?portals="+(portalsPage-1)} prefetch={false}>Servicios anteriores</Link>}{portals.length>MONITORING_PAGE_SIZE&&portalsPage<2001&&<Link href={"/client?portals="+(portalsPage+1)} prefetch={false}>Más servicios</Link>}</nav>
 {unavailable||q.grant!==undefined&&!selected?<p role="alert" className="notice">Acceso no disponible. Actualiza la selección.</p>:selected&&<>
 <h2>{selected.client_name}</h2><p className="muted">{selected.organization_name}</p>
 <p className="notice">Datos confirmados al consultar, no presencia en tiempo real. Sin nombres de operadores, coordenadas, evidencias ni detalle de incidentes.</p>
 {rows[0]&&<p className="muted">Corte: {new Date(rows[0].as_of).toISOString().replace("T"," ").slice(0,19)} UTC.</p>}
 <div className="shift-grid">{rows.slice(0,MONITORING_PAGE_SIZE).map(x=><section key={x.site_id} className="card shift-card"><h2>{x.site_name}</h2><div className="shift-attendance">{measures.map(([k,label])=><div key={k}><small>{label}</small><strong>{x[k]===null?"No disponible":x[k]}</strong></div>)}</div></section>)}</div>
 {!rows.length&&<p>Sin instalaciones en esta página.</p>}
 <nav className="instruction-pagination" aria-label="Instalaciones">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>MONITORING_PAGE_SIZE&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </>}
 </div></main>;
}
