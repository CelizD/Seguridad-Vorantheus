import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canViewPatrols} from "../../../../patrol.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
type Revision={revision_id:string;version:number;name:string;interval_minutes:number;created_at:string;current_revision:boolean;point_ids:string[];point_labels:string[];site_name:string;post_name:string};
export default async function HistoryPage({searchParams}:{searchParams:Promise<{route?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext(),{route}=await searchParams;
 if(!selected||!canViewPatrols(selected.role)||!isUuid(route))redirect("/account?status=forbidden");
 const {data,error}=await supabase.rpc("list_patrol_route_history",{p_org:selected.id,p_route:route});
 if(error)throw Error("Could not load route revisions");
 const rows:Revision[]=data??[];
 return <AdminShell title="Revisiones del recorrido" description={selected.name} email={user.email??""}>
  <nav className="section-nav"><Link className="nav-link" href="/account/patrols">Volver a recorridos</Link></nav>
  <p className="muted">Cada revisión conserva la frecuencia, nombre y orden de identificadores de punto. Los nombres visibles de los puntos corresponden a su configuración actual.</p>
  {rows.length>50&&<p className="notice">Se muestran las 50 revisiones más recientes; las anteriores se conservan en la base de datos.</p>}
  {!rows.length&&<section className="card"><p>Recorrido no disponible en tu ámbito.</p></section>}
  <div className="personnel-grid">{rows.slice(0,50).map(r=><section className="card personnel-item" key={r.revision_id}><div className="split-title"><h2>Versión {r.version} · {r.name}</h2><span className={"state-pill "+(r.current_revision?"positive":"neutral")}>{r.current_revision?"Actual":"Histórica"}</span></div><p className="muted">{r.site_name} / {r.post_name} · Cada {r.interval_minutes} min</p><small className="muted">{new Date(r.created_at).toLocaleString("es-MX",{timeZone:"UTC"})} UTC</small><ol className="route-summary">{r.point_labels.map((label,i)=><li key={r.point_ids[i]}>{label}</li>)}</ol></section>)}</div>
 </AdminShell>;
}
