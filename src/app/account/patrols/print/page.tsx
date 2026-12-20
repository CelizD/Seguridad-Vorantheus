import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { canManagePatrols,MAX_PRINT_LABELS } from "../../../../patrol.mjs";
import { AdminShell } from "../../../components/admin-shell";
import { PrintSelection } from "./selection";
import type {Point,Site} from "../types";
export const dynamic="force-dynamic";
export default async function PrintPage({searchParams}:{searchParams:Promise<{site?:string}>}){
 if(!authConfig())redirect("/?status=config");const {supabase,user,selected}=await loadContext();
 if(!selected||!canManagePatrols(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,siteRes=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(siteRes.error)throw Error("Could not load sites");
 const sites:Site[]=siteRes.data??[],site=sites.find(s=>s.id===query.site)??sites[0];
 let points:Point[]=[];
 if(site){const {data,error}=await supabase.rpc("list_patrol_points",{p_org:selected.id,p_site:site.id});if(error)throw Error("Could not load points");points=(data??[]).filter((p:Point)=>p.active);}
 return <AdminShell title="Imprimir etiquetas QR" description={selected.name} email={user.email??""}>
  <nav className="section-nav"><Link className="nav-link" href={"/account/patrols"+(site?"?site="+site.id:"")}>Volver a puntos</Link></nav>
  <p className="muted">Elige hasta {MAX_PRINT_LABELS} puntos activos de una instalación. Las hojas A4 contienen seis etiquetas y permiten imprimir, guardar como PDF o descargar cada QR en PNG.</p>
  {site?<><section className="card section-card"><form method="get" action="/account/patrols/print" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section><PrintSelection key={site.id} site={site.id} points={points}/></>:<section className="card"><p>Sin instalaciones disponibles.</p></section>}
 </AdminShell>;
}
