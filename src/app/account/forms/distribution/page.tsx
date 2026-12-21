import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {assignForm,cancelForm} from "./actions";
export const dynamic="force-dynamic";
type Candidate={user_id:string;display_name:string;role:string};
type Assignment={assignment_id:string;assigned_to:string;display_name:string;assigned_at:string;status:string};
const labels:Record<string,string>={pending:"Pendiente",submitted:"Respondido",cancelled:"Cancelado",unavailable:"Sin acceso",guard:"Guardia",supervisor:"Supervisor"};
const messages:Record<string,string>={assigned:"Formulario asignado.",cancelled:"Asignación cancelada.",completed:"La asignación ya fue respondida.",forbidden:"No se pudo autorizar la operación.",invalid:"Revisa los datos.",conflict:"Identificador de asignación reutilizado.",failed:"No se pudo confirmar. Consulta el estado antes de volver a asignar."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;template?:string;version?:string;after?:string;people?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(!q.site||!q.template||!isUuid(q.site)||!isUuid(q.template)||!q.version||!/^\d{1,3}$/.test(q.version)||Number(q.version)<1||Number(q.version)>100)redirect("/account/forms");
 const org=selected.id,site=q.site,template=q.template,version=q.version;
 const d=await supabase.rpc("get_form_template",{p_org:org,p_site:site,p_template:template,p_version:Number(version)});
 if(d.error?.code==="42501"||!d.data?.published)redirect("/account?status=forbidden");
 if(d.error||!isUuid(d.data.version_id))throw Error("Could not load published version");
 const versionId:string=d.data.version_id,after=q.after&&isUuid(q.after)?q.after:null,people=q.people&&isUuid(q.people)?q.people:null;
 const [a,c]=await Promise.all([supabase.rpc("list_form_assignments",{p_org:org,p_site:site,p_template:template,p_version:versionId,p_after:after}),supabase.rpc("list_form_recipients",{p_org:org,p_site:site,p_after:people})]);
 if(a.error?.code==="42501"||c.error?.code==="42501")redirect("/account?status=forbidden");
 if(a.error||c.error)throw Error("Could not load distribution");
 const rows:Assignment[]=a.data??[],candidates:Candidate[]=c.data??[];
 const base="/account/forms/distribution?"+new URLSearchParams({site,template,version});
 const hidden=<><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="template" value={template}/><input type="hidden" name="version" value={version}/><input type="hidden" name="version_id" value={versionId}/></>;
 return <AdminShell title="Distribuir formulario" description={selected.name} email={user.email??""}><Link className="nav-link" href={"/account/forms?"+new URLSearchParams({site,template,version})}>Volver a plantilla</Link>
 <h2>{d.data.name} · Versión {version}</h2>{q.status&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><h2>Nueva asignación</h2><p>Selecciona un guardia o supervisor habilitado en la instalación. Cada asignación admite una respuesta.</p>
 {candidates.length?<form className="form" action={assignForm}>{hidden}<input type="hidden" name="request" value={randomUUID()}/><label>Destinatario<select name="recipient" required>{candidates.map(x=><option value={x.user_id} key={x.user_id}>{x.display_name} · {labels[x.role]??x.role}</option>)}</select></label><button>Asignar formulario</button></form>:<p>No hay destinatarios en esta página.</p>}
 <nav className="section-nav">{people&&<Link href={base}>Primeros destinatarios</Link>}{candidates.length===100&&<Link href={base+"&people="+candidates[99].user_id}>Más destinatarios</Link>}</nav></section>
 <section className="card"><h2>Asignaciones</h2>{!rows.length&&<p>Sin asignaciones en esta página.</p>}{rows.map(x=><article className="shift-card" key={x.assignment_id}><strong>{x.display_name}</strong><p>{labels[x.status]??x.status} · {new Date(x.assigned_at).toISOString().slice(0,16).replace("T"," ")} UTC</p>{["pending","unavailable"].includes(x.status)&&<form className="form" action={cancelForm}>{hidden}<input type="hidden" name="assignment" value={x.assignment_id}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmar cancelación</label><button className="secondary">Cancelar asignación</button></form>}</article>)}
 <nav className="section-nav">{after&&<Link href={base}>Primera página</Link>}{rows.length===100&&<Link href={base+"&after="+rows[99].assignment_id}>Siguiente página</Link>}</nav></section></AdminShell>;
}
