import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {evidenceKey} from "../../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../../identity.mjs";
import {AdminShell} from "../../../../components/admin-shell";
import {FindingPhotoCapture} from "./photo";
export const dynamic="force-dynamic";
type Detail={finding_id:string;report_id:string;item:string;severity:string;description:string;reporter_id:string;created_by:string;created_at:string;state:string;revision:number;responsible_id:string|null;action_description:string|null;due_at:string|null;due_zone:string|null;can_upload:boolean};
type Event={event_id:string;revision:number;actor_id:string;action:string;note:string;responsible_id:string|null;due_at:string|null;due_zone:string|null;created_at:string};
type Photo={photo_id:string;revision:number;state:string;actor_id:string;sha256:string;size_bytes:number;redactions:number;uploaded_at:string};
const items:Record<string,string>={presence:"Presencia del personal",uniform:"Uniforme",logbook:"Bitácora",equipment:"Equipo",site_condition:"Condiciones de la instalación"};
const states:Record<string,string>={open:"Abierto",assigned:"En corrección",submitted:"Pendiente de verificación",closed:"Cerrado"};
const severity:Record<string,string>={low:"Baja",medium:"Media",high:"Alta"};
const actions:Record<string,string>={assign:"Asignación",submit:"Resolución enviada",verify:"Verificación y cierre",reopen:"Reapertura"};
const format=(v:string,z="UTC")=>new Date(v).toLocaleString("es-MX",{dateStyle:"short",timeStyle:"medium",timeZone:z});
export default async function FindingDetail({searchParams}:{searchParams:Promise<{site?:string;finding?:string;after?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams,org=selected.id;
 if(!isUuid(q.site)||!isUuid(q.finding))redirect("/account/supervisions/findings");
 const site=q.site,finding=q.finding,base="/account/supervisions/findings/detail?site="+site+"&finding="+finding;
 const raw=typeof q.after==="string"&&/^\d{1,10}$/.test(q.after)?Number(q.after):0,after=raw<=2147483647?raw:0;
 const r=await supabase.rpc("get_supervision_finding_detail",{p_org:org,p_site:site,p_finding:finding});
 if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load finding");}
 const f:Detail=r.data;
 if(!f||f.finding_id!==finding)redirect("/account?status=forbidden");
 if(after>f.revision)redirect(base);
 const [h,p]=await Promise.all([supabase.rpc("list_supervision_finding_history",{p_org:org,p_site:site,p_finding:finding,p_after:after}),supabase.rpc("list_supervision_finding_photos",{p_org:org,p_site:site,p_finding:finding})]);
 if(h.error||p.error){if(h.error?.code==="42501"||p.error?.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load finding history");}
 const events:Event[]=h.data??[],photos:Photo[]=p.data??[],configured=Boolean(evidenceKey());
 return <AdminShell title="Detalle del hallazgo" description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/supervisions/findings?site="+site}>Volver a hallazgos</Link></nav>
 <section className="card"><h2>{items[f.item]}</h2><p>{states[f.state]} · Prioridad {severity[f.severity]} · Revisión {f.revision}</p><p>{f.description}</p><p>Supervisión: {f.report_id}</p>{f.action_description&&<><p>Acción correctiva: {f.action_description}</p><p>Responsable: {f.responsible_id}</p>{f.due_at&&f.due_zone&&<p>Fecha límite: {format(f.due_at,f.due_zone)} · {f.due_zone}</p>}</>}</section>
 <section className="card"><h2>Historial de acciones</h2><div className="shift-grid">{after===0&&<article className="shift-card"><strong>Registro inicial · revisión 0</strong><p>{format(f.created_at)} UTC</p><p>Registrado por: {f.created_by}</p><p>Actor de supervisión: {f.reporter_id}</p><p>{f.description}</p></article>}{events.map(e=><article className="shift-card" key={e.event_id}><strong>{actions[e.action]} · revisión {e.revision}</strong><p>{format(e.created_at)} UTC</p><p>Actor: {e.actor_id}</p><p>{e.note}</p>{e.responsible_id&&<p>Responsable: {e.responsible_id}</p>}{e.due_at&&e.due_zone&&<p>Fecha límite: {format(e.due_at,e.due_zone)} · {e.due_zone}</p>}</article>)}</div><nav className="section-nav">{after>0&&<Link className="nav-link" href={base}>Primera página</Link>}{events.length===100&&events[99].revision<f.revision&&<Link className="nav-link" href={base+"&after="+events[99].revision}>Siguiente página</Link>}</nav></section>
 <section className="card"><h2>Fotografías protegidas</h2><p className="muted">Hasta 3 fotos por revisión y 20 por hallazgo. No acreditan presencia física ni sustituyen la verificación del gestor.</p>
 {f.can_upload&&<FindingPhotoCapture key={finding+"-"+f.revision} organization={org} actor={user.id} site={site} finding={finding} revision={f.revision} configured={configured}/>}
 {!f.can_upload&&<p className="muted">La revisión no admite nuevas fotos o alcanzó su límite.</p>}
 {!configured&&photos.length>0&&<p role="alert" className="notice">Las descargas requieren la configuración de la clave de evidencias.</p>}
 <div className="shift-grid">{photos.map(e=><article key={e.photo_id} className="shift-card"><strong>{states[e.state]} · revisión {e.revision}</strong><p>{format(e.uploaded_at)} UTC</p><p>Actor: {e.actor_id}</p><p>{Math.ceil(e.size_bytes/1024)} KB · {e.redactions} zonas ocultadas</p><small className="report-digest">SHA-256: {e.sha256}</small>{configured&&<a className="nav-link" href={"/api/supervision/evidence?"+new URLSearchParams({org,site,finding,photo:e.photo_id})} download>Descargar fotografía</a>}</article>)}</div>{!photos.length&&<p className="muted">Aún no hay fotografías.</p>}</section>
 </AdminShell>;
}
