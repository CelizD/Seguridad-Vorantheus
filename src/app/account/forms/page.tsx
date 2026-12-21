import Link from "next/link";
import {randomUUID} from "node:crypto";
import {FormCapture} from "./capture";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {validFormFields,type FormField} from "../../../forms.mjs";
import {AdminShell} from "../../components/admin-shell";
import {createTemplate,saveDraft,publishTemplate} from "./actions";
import {FormBuilder,FormPreview} from "./builder";
export const dynamic="force-dynamic";
type Template={template_id:string;code:string;name:string;version_no:number;published:boolean;has_draft:boolean};
type Version={version_no:number;name:string;published:boolean;published_at:string|null};
type Detail={template_id:string;code:string;revision:number|null;version_id:string;version_no:number;name:string;fields:FormField[];published:boolean;latest:boolean;versions:Version[]};
const messages:Record<string,string>={created:"Plantilla creada como borrador.",saved:"Borrador guardado.",published:"Versión publicada. Ya no se puede editar.",invalid:"Revisa la definición del formulario.",duplicate:"El código ya está en uso.",stale:"La plantilla cambió o alcanzó el límite de versiones. Consulta su estado actual.",failed:"No se pudo completar la operación.",selection:"Cambió la empresa seleccionada."};
export default async function FormsPage({searchParams}:{searchParams:Promise<{site?:string;after?:string;template?:string;version?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const q=await searchParams,org=selected.id,manager=selected.role!=="supervisor";
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","forms").maybeSingle();
 if(m.error)throw Error("Could not verify forms module");
 if(!m.data?.enabled)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const after=typeof q.after==="string"&&/^[A-Z0-9-]{1,32}$/.test(q.after)?q.after:null;
 let rows:Template[]=[],detail:Detail|null=null;
 if(site){
  const r=await supabase.rpc("list_form_templates",{p_org:org,p_site:site.id,p_after:after});
  if(r.error){if(r.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load forms");}rows=r.data??[];
  if(q.template!==undefined){
   if(!isUuid(q.template))redirect("/account/forms?site="+site.id);
   const version=typeof q.version==="string"&&/^\d{1,3}$/.test(q.version)&&Number(q.version)>=1&&Number(q.version)<=100?Number(q.version):null;
   const d=await supabase.rpc("get_form_template",{p_org:org,p_site:site.id,p_template:q.template,p_version:version});
   if(d.error){if(d.error.code==="42501")redirect("/account?status=forbidden");throw Error("Could not load form");}
   detail=d.data;if(!detail||!validFormFields(detail.fields))throw Error("Invalid template response");
  }
 }
 const base="/account/forms?site="+(site?.id??"");
 return <AdminShell title="Formularios configurables" description={selected.name} email={user.email??""}>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p className="notice" role="status">{messages[q.status]}</p>}
 {site?<><section className="card"><form method="get" className="shift-filters"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Plantillas de {site.name}</h2><Link className="nav-link" href={"/account/forms/responses?site="+site.id}>Consultar respuestas</Link><div className="shift-grid">{rows.map(r=><article className="shift-card" key={r.template_id}><strong>{r.code} · {r.name}</strong><p>Versión {r.version_no} · {r.published?"Publicada":"Borrador"}</p><Link className="nav-link" href={base+"&template="+r.template_id}>Abrir plantilla</Link></article>)}</div>{!rows.length&&<p className="muted">Sin plantillas en esta página.</p>}<nav className="section-nav">{after&&<Link className="nav-link" href={base}>Primera página</Link>}{rows.length===100&&<Link className="nav-link" href={base+"&after="+rows[99].code}>Siguiente página</Link>}{manager&&detail&&<Link className="nav-link" href={base}>Nueva plantilla</Link>}</nav></section>
 {detail?.published&&<FormCapture key={detail.version_id} fields={detail.fields} organization={org} site={site.id} template={detail.template_id} version={detail.version_id} requestId={randomUUID()}/>} 
 {detail?<section className="card"><h2>{detail.name}</h2><p>{detail.code} · Versión {detail.version_no} · {detail.published?"Publicada":"Borrador"}</p>{manager&&detail.published&&<Link className="nav-link" href={"/account/forms/distribution?"+new URLSearchParams({site:site.id,template:detail.template_id,version:String(detail.version_no)})}>Distribuir versión</Link>}<nav className="section-nav">{detail.versions.map(v=><Link className="nav-link" key={v.version_no} href={base+"&template="+detail!.template_id+"&version="+v.version_no}>v{v.version_no} {v.published?"publicada":"borrador"}</Link>)}</nav>
 {manager&&detail.latest&&detail.revision!==null?<><h3>{detail.published?"Preparar nueva versión":"Editar borrador"}</h3>{detail.published&&<p className="muted">Guardar crea otro borrador; la versión publicada no cambia.</p>}<FormBuilder key={detail.template_id+"-"+detail.revision} initialFields={detail.fields} initialName={detail.name} organization={org} site={site.id} template={detail.template_id} revision={detail.revision} action={saveDraft}/>{!detail.published&&<form className="form" action={publishTemplate}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="template" value={detail.template_id}/><input type="hidden" name="revision" value={detail.revision}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmo publicar el borrador guardado como versión inmutable</label><button>Publicar versión</button></form>}</>:<FormPreview key={detail.version_id} fields={detail.fields}/>}</section>:manager?<section className="card"><h2>Nueva plantilla</h2><FormBuilder key={site.id} initialFields={[]} initialName="" organization={org} site={site.id} action={createTemplate}/></section>:null}</>:<p>Sin instalaciones disponibles.</p>}
 </AdminShell>;
}
