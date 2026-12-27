import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {isUuid} from "../../../identity.mjs";
import {canReadEmergencyPoints,canManageEmergencyPoints,validEmergencyPoint} from "../../../emergencies.mjs";
import type {EmergencyPoint} from "../../../emergencies.mjs";
import {registerPoint,retirePoint} from "./actions";
export const dynamic="force-dynamic";
const messages:Record<string,string>={invalid:"Revisa el puesto y la confirmación.",duplicate:"El puesto ya está habilitado o existe una solicitud con datos distintos.",saved:"Referencia de coordinación habilitada.",retired:"Configuración retirada. Para habilitar nuevamente, crea una nueva configuración.",failed:"No se confirmó la operación. Consulta la lista antes de reintentar."};
type Named={id:string;name:string};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;state?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadEmergencyPoints(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","emergencies").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Named[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=isUuid(q.after)?q.after:null,manager=canManageEmergencyPoints(selected.role);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const state=q.state==="active"||q.state==="retired"?q.state:"all";
 let rows:EmergencyPoint[]=[],posts:Named[]=[];
 if(site){
  const v=await supabase.rpc("list_emergency_coordination_points",{p_org:selected.id,p_site:site.id,p_after:after,p_state:state});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validEmergencyPoint))throw Error("Could not load emergency coordination points");
  rows=v.data;
  if(manager){
   const p=await supabase.from("posts").select("id,name").eq("organization_id",selected.id).eq("site_id",site.id).order("name").order("id");
   if(p.error)throw Error("Could not load posts");
   posts=p.data??[];
  }
 }
 const href=(cursor?:string)=>"/account/emergencies?"+new URLSearchParams({site:site?.id??"",state,...(cursor?{after:cursor}:{})});
 return <AdminShell title="Emergencias · Solo simulación" description={selected.name+" · Referencias de coordinación"} email={user.email??""}>
 <p className="notice">Configuración administrativa de referencias de coordinación para sandbox. No indica zonas seguras ni activa alertas, llamadas, instrucciones operativas o despachos. No usar como canal de emergencia real.</p>
 {manager&&<p><Link href={"/account/emergencies/coordination"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Seguimiento de eventos simulados</Link> · <Link href={"/account/emergencies/history"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Historial y reportes</Link></p>}
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status">{messages[q.status]}</p>}
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todos</option><option value="active">Activos</option><option value="retired">Retirados</option></select></label><button>Consultar</button></form></section>
 {manager&&<section className="card"><h2>Habilitar referencia</h2>{posts.length?<form action={registerPoint} className="form">
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Puesto<select name="post" required>{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo registrar este puesto como referencia administrativa de coordinación, sin activar una alerta.</label><button>Habilitar</button></form>:<p>No hay puestos disponibles.</p>}</section>}
 <section className="card"><h2>Referencias de coordinación · {site.name}</h2>{!rows.length?<p className="muted">No hay referencias en esta página.</p>:<div className="table-wrap" role="region" aria-label="Referencias de coordinación" tabIndex={0}><table className="admin-table"><thead><tr><th scope="col">Puesto</th><th scope="col">Estado</th><th scope="col">Alta UTC</th>{manager&&<th scope="col">Acción</th>}</tr></thead><tbody>{rows.slice(0,50).map(v=><tr key={v.point_id}><th scope="row">{v.post_name}</th><td>{v.retired_at?"Retirado":"Activo"}</td><td><time dateTime={v.created_at}>{new Date(v.created_at).toISOString().slice(0,10)}</time></td>{manager&&<td>{!v.retired_at&&<form action={retirePoint} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="point" value={v.point_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo retirar esta configuración.</label><button className="secondary">Retirar</button></form>}</td>}</tr>)}</tbody></table></div>}
 <nav className="instruction-pagination" aria-label="Páginas de referencias">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].point_id)} prefetch={false}>Siguiente</Link>}</nav></section>
 </>}
 </AdminShell>;
}
