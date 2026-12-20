import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canManageInstructions,canSuperviseInstructions,instructionPage,instructionState,INSTRUCTION_PAGE_SIZE} from "../../../instructions.mjs";
import {AdminShell} from "../../components/admin-shell";
import {InstructionEditor,InstructionPriority,InstructionStatus,PageLinks,instructionTime} from "./shared";
import type {InstructionSummary} from "./types";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;state?:string;page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canSuperviseInstructions(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,org=selected.id,manager=canManageInstructions(selected.role),state=instructionState(query.state)?query.state:"all",page=instructionPage(query.page);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name");
 if(error)throw Error("Could not load sites");
 const site=(sites??[]).find(s=>s.id===query.site)??sites?.[0];
 let rows:InstructionSummary[]=[],posts:{id:string;name:string}[]=[];
 if(site){
  const [result,p]=await Promise.all([supabase.rpc("list_instructions",{p_org:org,p_site:site.id,p_state:state,p_offset:(page-1)*INSTRUCTION_PAGE_SIZE}),supabase.from("posts").select("id,name").eq("organization_id",org).eq("site_id",site.id).order("name")]);
  if(result.error||p.error)throw Error("Could not load instructions");rows=result.data??[];posts=p.data??[];
 }
 return <AdminShell title="Consignas operativas" description={selected.name+" · Publicación y seguimiento de lectura"} email={user.email??""}>
 <InstructionStatus status={query.status}/>
 {!site?<section className="card"><h2>No hay instalaciones disponibles</h2><p className="muted">Crea o solicita asignación a una instalación para utilizar este módulo.</p></section>:<>
 <section className="card section-card"><form className="shift-filters" method="get" action="/account/instructions"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><label>Estado<select name="state" defaultValue={state}><option value="all">Todas</option><option value="active">Vigentes</option><option value="archived">Archivadas</option></select></label><button>Consultar</button></form></section>
 {manager&&<section className="card section-card"><details><summary>Publicar nueva consigna</summary><InstructionEditor organization={org} site={site.id} posts={posts}/></details></section>}
 <h2 className="section-heading">Consignas · {site.name}</h2>
 {!rows.length?<section className="card"><p>No hay consignas en esta página.</p></section>:<div className="instruction-grid">{rows.slice(0,INSTRUCTION_PAGE_SIZE).map(r=><article className="card instruction-card" key={r.instruction_id}><div className="instruction-tags"><span className={"state-pill "+(r.active?"positive":"neutral")}>{r.active?"Vigente":"Archivada"}</span><InstructionPriority priority={r.priority}/></div><h2>{r.title}</h2><small>{r.post_name??"Toda la instalación"} · Versión {r.version}</small><small>Publicada {instructionTime(r.published_at)}</small><div className="instruction-progress"><strong>{r.current_read} de {r.current_expected} asignados confirmaron</strong><progress max={Math.max(1,r.current_expected)} value={r.current_read} aria-label="Lecturas del personal asignado"/></div><small>{r.total_read} confirmaciones históricas de esta versión</small><Link className="nav-link" href={"/account/instructions/"+r.instruction_id} prefetch={false}>Ver versión y lecturas</Link></article>)}</div>}
 <PageLinks page={page} more={rows.length>INSTRUCTION_PAGE_SIZE} url={n=>"/account/instructions?"+new URLSearchParams({site:site.id,state,page:String(n)})} label="Páginas de consignas"/>
 </>}
 </AdminShell>;
}
