import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
type Row={response_id:string;template_id:string;code:string;name:string;version_no:number;submitted_by:string;submitted_at:string;assignment_id:string|null};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;template?:string;after?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 if(!q.site||!isUuid(q.site))redirect("/account/forms");
 const org=selected.id,site=q.site,template=isUuid(q.template)?q.template:null,after=isUuid(q.after)?q.after:null;
 const r=await supabase.rpc("list_form_responses",{p_org:org,p_site:site,p_template:template,p_after:after});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load responses");
 const rows:Row[]=r.data??[],base="/account/forms/responses?site="+site+(template?"&template="+template:"");
 return <AdminShell title={selected.role==="supervisor"?"Mis respuestas":"Respuestas registradas"} description={selected.name} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/forms?site="+site}>Volver a plantillas</Link>{template&&<Link className="nav-link" href={"/account/forms/responses?site="+site}>Todas las plantillas</Link>}</nav>
 <section className="card">{!rows.length&&<p>No hay respuestas en esta página.</p>}{rows.map(r=><article className="shift-card" key={r.response_id}><strong>{r.code} · {r.name} · v{r.version_no}</strong><p>{new Date(r.submitted_at).toISOString().slice(0,16).replace("T"," ")} UTC · {r.assignment_id?"Asignada":"Directa"}</p><p>Folio: {r.response_id}</p><Link href={"/account/forms/responses/detail?"+new URLSearchParams({site,response:r.response_id})} className="nav-link" prefetch={false}>Consultar respuesta</Link></article>)}<nav className="section-nav">{after&&<Link href={base}>Primera página</Link>}{rows.length===100&&<Link href={base+"&after="+rows[99].response_id}>Siguiente página</Link>}</nav></section></AdminShell>;
}
