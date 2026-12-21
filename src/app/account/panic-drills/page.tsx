import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {instructionPage} from "../../../instructions.mjs";
export const dynamic="force-dynamic";
type Site={id:string;name:string};
type Drill={drill_id:string;post_id:string;shift_id:string;mode:string;recorded_at:string};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","panic_drills").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),page=Math.min(instructionPage(q.page),2001);
 let rows:Drill[]=[],posts:{id:string;name:string}[]=[];
 if(site){const [d,p]=await Promise.all([supabase.rpc("list_panic_drills",{p_org:selected.id,p_site:site.id,p_offset:(page-1)*50}),supabase.from("posts").select("id,name").eq("organization_id",selected.id).eq("site_id",site.id)]);
 if(d.error?.code==="42501")redirect("/account?status=forbidden");if(d.error||p.error)throw Error("Could not load drills");rows=d.data??[];posts=p.data??[];}
 const href=(n:number)=>"/account/panic-drills?"+new URLSearchParams({site:site?.id??"",page:String(n)});
 return <AdminShell title="Historial de simulacros" description={selected.name+" · Sólo entrenamiento, no son alertas reales."} email={user.email??""}>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required><option value="" disabled>Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button className="secondary">Consultar</button></form></section>
 {!rows.length?<p className="muted">No hay ejercicios registrados en esta página.</p>:rows.slice(0,50).map(d=><article className="card" key={d.drill_id}><strong>Simulacro registrado · {posts.find(p=>p.id===d.post_id)?.name??"Puesto"}</strong><p>{new Date(d.recorded_at).toISOString()} · Sin envío de alerta</p><small>Recibo: {d.drill_id}</small></article>)}
 <nav className="instruction-pagination" aria-label="Páginas de simulacros">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>50&&page<2001&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></AdminShell>;
}
