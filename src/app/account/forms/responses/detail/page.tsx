import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {evidenceKey} from "../../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../../identity.mjs";
import {validFormFields,type FormField} from "../../../../../forms.mjs";
import {AdminShell} from "../../../../components/admin-shell";
import {FormPhotoCapture} from "../photo";
export const dynamic="force-dynamic";
type Detail={response_id:string;organization_id:string;site_id:string;template_id:string;version_id:string;version_no:number;name:string;code:string;fields:FormField[];answers:Record<string,unknown>;submitted_by:string;submitted_at:string;assignment_id:string|null};
type Photo={photo_id:string;slot:number;sha256:string;size_bytes:number;redactions:number;uploaded_at:string};
function answer(v:unknown){return v===true?"Sí":v===false?"No":v===undefined?"Sin respuesta":String(v);}
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;response?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor","guard"].includes(selected.role)||!isUuid(q.site)||!isUuid(q.response))redirect("/account?status=forbidden");
 const org=selected.id,site=q.site,response=q.response;
 const [r,p]=await Promise.all([supabase.rpc("get_form_response",{p_org:org,p_site:site,p_response:response}),supabase.rpc("list_form_response_photos",{p_org:org,p_site:site,p_response:response})]);
 if(r.error?.code==="42501"||p.error?.code==="42501")redirect("/account?status=forbidden");if(r.error||p.error)throw Error("Could not load response");
 const d:Detail=r.data,photos:Photo[]=p.data??[];
 if(!d||d.response_id!==response||d.organization_id!==org||d.site_id!==site||!validFormFields(d.fields)||!d.answers||typeof d.answers!=="object"||Array.isArray(d.answers))throw Error("Invalid response record");
 const manager=["owner","admin"].includes(selected.role),guard=selected.role==="guard",back=guard?"/guard/forms":"/account/forms/responses?site="+site;
 const params=new URLSearchParams({org,site,response});
 const content=<><Link href={back} className="nav-link" prefetch={false}>{guard?"Volver a mis formularios":"Volver a respuestas"}</Link>
 <section className="card"><h2>{d.code} · {d.name} · v{d.version_no}</h2><p>Folio: {d.response_id}</p><p>Registrado: {new Date(d.submitted_at).toISOString().replace("T"," ").slice(0,19)} UTC</p><p>Autor: {d.submitted_by}</p><p>{d.assignment_id?"Respuesta asignada":"Captura directa"}</p>
 <dl>{d.fields.map(f=><div key={f.key}><dt><strong>{f.label}</strong></dt><dd style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{answer(Object.hasOwn(d.answers,f.key)?d.answers[f.key]:undefined)}</dd></div>)}</dl>
 {manager&&<form method="post" action={"/api/forms/export?"+params}><button>Exportar respuesta JSON</button></form>}</section>
 <section className="card"><h2>Evidencias ({photos.length}/3)</h2>{!photos.length&&<p>Sin fotografías adjuntas.</p>}{photos.map(p=><article className="shift-card" key={p.photo_id}><strong>Fotografía {p.slot}</strong><p>{p.size_bytes} bytes · {p.redactions} ocultamientos</p><small style={{overflowWrap:"anywhere"}}>SHA-256: {p.sha256}</small><p><a href={"/api/forms/evidence?"+params+"&photo="+p.photo_id} download>Descargar fotografía protegida</a></p></article>)}
 {d.submitted_by===user.id&&photos.length<3&&<FormPhotoCapture organization={org} actor={user.id} site={site} responseId={response} configured={Boolean(evidenceKey())}/>}</section></>;
 return guard?<main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link">Operación</Link></header><div className="guard-main"><h1>Respuesta del formulario</h1>{content}</div></main>:<AdminShell title="Detalle de respuesta" email={user.email??""} description={selected.name}>{content}</AdminShell>;
}
