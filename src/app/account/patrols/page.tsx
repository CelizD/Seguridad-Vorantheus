import Link from "next/link";
import { redirect } from "next/navigation";
import { authConfig } from "../../../lib/config";
import { loadContext } from "../../../lib/context";
import { canManagePatrols,canViewPatrols } from "../../../patrol.mjs";
import { AdminShell } from "../../components/admin-shell";
import { savePoint,changePoint,toggleRoute } from "./actions";
import { RouteEditor } from "./route-editor";
import type {Point,PatrolRoute,Site,Post} from "./types";
export const dynamic="force-dynamic";
const messages:Record<string,string>={saved:"Cambios guardados.",rotated:"Se emitió un QR nuevo. El anterior quedó revocado; reemplaza la etiqueta física.",duplicate:"El código del punto ya existe en esta instalación.",stale:"Otro cambio modificó este registro. Revisa la versión actual y vuelve a intentarlo.",dependent:"El punto pertenece a un recorrido activo o el recorrido contiene puntos inactivos. Revisa su configuración.",limit:"Se alcanzó el límite inicial de 500 puntos o recorridos por instalación.",invalid:"Revisa los campos y el orden de puntos.",failed:"No se pudo guardar. Revisa permisos, instalación y asignaciones.",selection:"Cambió la empresa seleccionada."};
function Hidden({org,site,point}:{org:string;site:string;point?:Point}){return <><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="point" value={point?.point_id??""}/><input type="hidden" name="revision" value={point?.revision??""}/></>;}
function PointEditor({org,site,point}:{org:string;site:string;point?:Point}){
 return <form className="form" action={savePoint}><Hidden org={org} site={site} point={point}/>
  <label>Código del punto<input name="code" maxLength={32} required defaultValue={point?.point_code??""} placeholder="P-001"/></label>
  <label>Nombre / ubicación descriptiva<input name="name" maxLength={100} required defaultValue={point?.name??""}/></label>
  <label>Indicaciones opcionales<input name="instructions" maxLength={240} defaultValue={point?.instructions??""}/></label>
  <details><summary>Referencia GPS opcional</summary><div className="form point-gps"><p className="muted">Completa los tres campos o déjalos vacíos. Se usarán para validar el recorrido en F03.02.</p><label>Latitud<input name="latitude" type="number" min={-90} max={90} step="any" defaultValue={point?.latitude??""}/></label><label>Longitud<input name="longitude" type="number" min={-180} max={180} step="any" defaultValue={point?.longitude??""}/></label><label>Radio (m)<input name="radius" type="number" min={10} max={500} defaultValue={point?.radius_m??""}/></label></div></details>
  <button>{point?"Guardar punto":"Crear punto + QR"}</button>
 </form>;
}
export default async function PatrolPage({searchParams}:{searchParams:Promise<{site?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canViewPatrols(selected.role))redirect("/account?status=forbidden");
 const manager=canManagePatrols(selected.role),org=selected.id,query=await searchParams;
 const siteRes=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name");
 if(siteRes.error)throw Error("Could not load patrol sites");
 const sites:Site[]=siteRes.data??[],site=sites.find(s=>s.id===query.site)??sites[0];
 let points:Point[]=[],routes:PatrolRoute[]=[],posts:Post[]=[];
 if(site){
  const [p,r,po]=await Promise.all([supabase.rpc("list_patrol_points",{p_org:org,p_site:site.id}),supabase.rpc("list_patrol_routes",{p_org:org,p_site:site.id}),supabase.from("posts").select("id,name,site_id").eq("organization_id",org).eq("site_id",site.id).order("name")]);
  if(p.error||r.error||po.error)throw Error("Could not load patrol configuration");
  points=p.data??[];routes=r.data??[];posts=po.data??[];
 }
 return <AdminShell title="Puntos y recorridos" description={selected.name} email={user.email??""}>
  <nav className="section-nav"><Link className="nav-link" href="/account/patrols/runs" prefetch={false}>Historial de rondines</Link>{manager&&<Link className="nav-link" href={"/account/patrols/print"+(site?"?site="+site.id:"")} prefetch={false}>Imprimir etiquetas QR</Link>}<Link className="nav-link" href="/account/patrols/verify" prefetch={false}>Comprobar etiqueta QR</Link>{manager&&<Link className="nav-link" href="/account/admin">Instalaciones y puestos</Link>}</nav>
  {typeof query.status==="string"&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
  {!site?<section className="card"><h2>Sin instalaciones disponibles</h2><p className="muted">Primero crea o solicita la asignación de una instalación.</p></section>:<>
  <section className="card section-card"><form method="get" action="/account/patrols" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
  <div className="stat-grid"><div className="stat"><span>Puntos activos</span><strong>{points.filter(p=>p.active).length}</strong></div><div className="stat"><span>Recorridos activos</span><strong>{routes.filter(r=>r.enabled).length}</strong></div><div className="stat"><span>Puestos</span><strong>{posts.length}</strong></div></div>
  {(points.length>500||routes.length>500)&&<p className="notice" role="alert">La vista está limitada a 500 registros por instalación.</p>}
  {manager&&<div className="account-grid section-card">
   <section className="card"><h2>Nuevo punto de control</h2><p className="muted">Se emitirá un QR único al guardar.</p><PointEditor org={org} site={site.id}/></section>
   <section className="card"><h2>Nuevo recorrido</h2><p className="muted">Organiza puntos de una instalación para un puesto. Frecuencia inicial de una hora; activa el recorrido al concluir.</p><RouteEditor key={site.id} organization={org} site={site.id} points={points} posts={posts}/></section>
  </div>}
  <h2 className="section-heading">Puntos de control · {site.name}</h2>
  {!points.length&&<section className="card"><p>Sin puntos de control todavía.</p></section>}
  <div className="personnel-grid">{points.slice(0,500).map(p=><section className="card personnel-item" key={p.point_id+":"+p.revision}>
   <div className="split-title"><h2>{p.point_code}</h2><span className={"state-pill "+(p.active?"positive":"neutral")}>{p.active?"Activo":"Inactivo"}</span></div>
   <strong>{p.name}</strong>{p.instructions&&<p className="muted">{p.instructions}</p>}
   <small className="muted">{p.has_location?"GPS configurado":"Sin referencia GPS"} · Revisión {p.revision}</small>
   {manager&&<>
   {p.active&&<Link className="nav-link" target="_blank" rel="noopener" href={"/account/patrols/print/sheet?site="+site.id+"&point="+p.point_id} prefetch={false}>Imprimir QR de este punto</Link>}
   <details><summary>Editar punto</summary><PointEditor org={org} site={site.id} point={p}/></details>
   {p.active&&<details><summary>Reemplazar QR</summary><form action={changePoint} className="form"><Hidden org={org} site={site.id} point={p}/><input type="hidden" name="action" value="rotate"/><p className="muted">El QR anterior no será válido. Debes sustituir la etiqueta física.</p><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo el reemplazo</label><button className="secondary">Emitir QR nuevo</button></form></details>}
   <form action={changePoint}><Hidden org={org} site={site.id} point={p}/><input type="hidden" name="action" value={p.active?"deactivate":"activate"}/><button className="secondary" disabled={p.active&&p.used_by_active_route}>{p.active?"Desactivar punto":"Reactivar y emitir QR"}</button></form>
   {p.active&&p.used_by_active_route&&<small className="muted">Usado por un recorrido activo. Retíralo o pausa el recorrido antes de desactivarlo.</small>}
   </>}
  </section>)}</div>
  <h2 className="section-heading">Recorridos · {site.name}</h2>
  {!routes.length&&<section className="card"><p>Sin recorridos todavía.</p></section>}
  <div className="personnel-grid">{routes.slice(0,500).map(r=><section className="card personnel-item" key={r.route_id}>
   <div className="split-title"><h2>{r.name}</h2><span className={"state-pill "+(r.enabled?"positive":"neutral")}>{r.enabled?"Activo":"Desactivado"}</span></div><p className="muted">{r.post_name} · Cada {r.interval_minutes} min · Versión {r.version}</p>
   <Link className="nav-link" href={"/account/patrols/history?route="+r.route_id} prefetch={false}>Ver revisiones</Link>
   <ol className="route-summary">{r.point_labels.map((label,i)=><li key={r.point_ids[i]}>{label}</li>)}</ol>
   {manager&&<><details><summary>Editar recorrido (nueva revisión)</summary><RouteEditor key={r.revision_id} organization={org} site={site.id} points={points} posts={posts} route={r}/></details>
    <form action={toggleRoute}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="route" value={r.route_id}/><input type="hidden" name="expected" value={r.revision_id}/><input type="hidden" name="enabled" value={String(!r.enabled)}/><button className="secondary">{r.enabled?"Pausar recorrido":"Activar recorrido"}</button></form></>}
  </section>)}</div>
  </>}
 </AdminShell>;
}
