import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canUseGuardWorkspace} from "../../../guard-queue.mjs";
import {isUuid} from "../../../identity.mjs";
import {validFormFields} from "../../../forms.mjs";
import {FormCapture} from "../../account/forms/capture";
export const dynamic="force-dynamic";
export const metadata={title:"Mis formularios | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
type Assignment={assignment_id:string;site_name:string;code:string;name:string;version_no:number;status:string};
const labels:Record<string,string>={pending:"Pendiente",submitted:"Respondido",cancelled:"Cancelado"};
export default async function Page({searchParams}:{searchParams:Promise<{assignment?:string;after?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!canUseGuardWorkspace(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,after=q.after&&isUuid(q.after)?q.after:null;
 const r=await supabase.rpc("list_my_form_assignments",{p_org:org,p_after:after});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");
 if(r.error)throw Error("Could not load assignments");
 const rows:Assignment[]=r.data??[];
 let detail=null;
 if(q.assignment){if(!isUuid(q.assignment))redirect("/guard/forms");const d=await supabase.rpc("get_my_form_assignment",{p_org:org,p_assignment:q.assignment});
 if(d.error?.code==="42501")redirect("/account?status=forbidden");if(d.error)throw Error("Could not load assignment");detail=d.data;}
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main"><h1>Mis formularios</h1><p className="muted">{selected.name} · Requiere conexión</p>
 {detail?<section className="card"><Link href="/guard/forms" prefetch={false}>Volver a mis formularios</Link><h2>{detail.name} · v{detail.version_no}</h2><p>{detail.site_name} · {labels[detail.status]??detail.status}</p>{detail.status==="pending"&&validFormFields(detail.fields)?<FormCapture key={detail.assignment_id} fields={detail.fields} organization={org} site={detail.site_id} template={detail.template_id} version={detail.version_id} requestId={detail.assignment_id} assignment={detail.assignment_id}/>:detail.status==="submitted"?<><p>Folio: {detail.response_id}</p><Link className="nav-link" href={"/account/forms/responses/detail?"+new URLSearchParams({site:detail.site_id,response:detail.response_id})} prefetch={false}>Ver respuesta y evidencias</Link></>:null}</section>:<section className="card">{!rows.length&&<p>No hay formularios asignados en esta página.</p>}{rows.map(x=><article className="shift-card" key={x.assignment_id}><strong>{x.name} · v{x.version_no}</strong><p>{x.site_name} · {labels[x.status]??x.status}</p><Link href={"/guard/forms?assignment="+x.assignment_id} prefetch={false}>Abrir</Link></article>)}<nav className="section-nav">{after&&<Link href="/guard/forms" prefetch={false}>Primera página</Link>}{rows.length===100&&<Link href={"/guard/forms?after="+rows[99].assignment_id} prefetch={false}>Siguiente página</Link>}</nav></section>}</div></main>;
}
