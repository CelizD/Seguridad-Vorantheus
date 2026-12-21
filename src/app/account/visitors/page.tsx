import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canViewTeamLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {VISITOR_PURPOSES,visitorState} from "../../../visitors.mjs";
import {AdminShell} from "../../components/admin-shell";
export const dynamic="force-dynamic";
type Visit={visit_id:string;visitor_name:string;purpose:string;post_name:string;entered_at:string;exited_at:string|null};
const time=(s:string)=>new Date(s).toISOString().replace("T"," ").slice(0,16)+" UTC";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string;state?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewTeamLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page),state=visitorState(query.state);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(error)throw Error("Could not load sites");
 const site=(sites??[]).find(s=>s.id===query.site)??sites?.[0];let rows:Visit[]=[];
 if(site){const r=await supabase.rpc("list_site_visitors",{p_org:selected.id,p_site:site.id,p_state:state,p_offset:(page-1)*20});if(r.error)throw Error("Could not load visitors");rows=r.data??[];}
 const href=(n:number)=>"/account/visitors?"+new URLSearchParams({site:site?.id??"",state,page:String(n)});
 return <AdminShell title="Control de visitantes" description={selected.name+" · Historial por instalación"} email={user.email??""}>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todas</option><option value="open">Presentes</option><option value="closed">Salieron</option></select></label><button>Consultar</button></form></section>
 <div className="instruction-grid">{rows.length===0?<p>No hay visitas en esta página.</p>:rows.slice(0,20).map(v=><article key={v.visit_id} className="card instruction-card"><span className={"state-pill "+(v.exited_at?"neutral":"positive")}>{v.exited_at?"Salió":"Presente"}</span><h2>{v.visitor_name}</h2><p>{v.post_name} · {VISITOR_PURPOSES[v.purpose]}</p><small>Entrada: {time(v.entered_at)}</small>{v.exited_at&&<small>Salida: {time(v.exited_at)}</small>}</article>)}</div>
 <nav className="instruction-pagination" aria-label="Paginación de visitantes">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></>}
 </AdminShell>;
}
