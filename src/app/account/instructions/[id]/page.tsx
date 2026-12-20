import Link from "next/link";
import {notFound,redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageInstructions,canSuperviseInstructions,instructionPage,INSTRUCTION_PAGE_SIZE} from "../../../../instructions.mjs";
import {AdminShell} from "../../../components/admin-shell";
import {InstructionEditor,InstructionPriority,InstructionStatus,PageLinks,instructionTime} from "../shared";
import {archiveInstruction} from "../actions";
import type {InstructionDetail,InstructionReader,InstructionVersion} from "../types";
export const dynamic="force-dynamic";
export default async function Page({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{revision?:string;versions?:string;readers?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,user,selected}=await loadContext();
 if(!selected||!canSuperviseInstructions(selected.role))redirect("/account?status=forbidden");
 const {id}=await params,q=await searchParams,org=selected.id;
 if(!isUuid(id)||(q.revision&&!isUuid(q.revision)))notFound();
 const result=await supabase.rpc("get_instruction",{p_org:org,p_instruction:id,p_revision:q.revision??null});
 if(result.error)throw Error("Could not load instruction");if(!result.data)notFound();
 const detail=result.data as InstructionDetail,latest=detail.revision_id===detail.current_revision_id,vPage=instructionPage(q.versions),rPage=instructionPage(q.readers),manager=canManageInstructions(selected.role);
 const [versions,readers]=await Promise.all([supabase.rpc("list_instruction_versions",{p_org:org,p_instruction:id,p_offset:(vPage-1)*INSTRUCTION_PAGE_SIZE}),supabase.rpc("list_instruction_receipts",{p_org:org,p_instruction:id,p_revision:detail.revision_id,p_offset:(rPage-1)*INSTRUCTION_PAGE_SIZE})]);
 if(versions.error||readers.error)throw Error("Could not load instruction receipts");
 const revisions:InstructionVersion[]=versions.data??[],receipts:InstructionReader[]=readers.data??[];
 const url=(revision:string,v:number,r:number)=>"/account/instructions/"+id+"?"+new URLSearchParams({revision,versions:String(v),readers:String(r)});
 return <AdminShell title="Detalle de consigna" description={selected.name+" · "+detail.site_name} email={user.email??""}>
 <nav className="section-nav"><Link href={"/account/instructions?site="+detail.site_id} className="nav-link" prefetch={false}>Volver a consignas</Link>{!latest&&<Link href={"/account/instructions/"+id} className="nav-link" prefetch={false}>Ver versión actual</Link>}</nav><InstructionStatus status={q.status}/>
 <section className="card section-card instruction-card"><div className="instruction-tags"><InstructionPriority priority={detail.priority}/><span className={"state-pill "+(latest&&detail.active?"positive":"neutral")}>{!latest?"Versión histórica":detail.active?"Vigente":"Archivada"}</span></div>
 <h2>{detail.title}</h2><p className="muted">{detail.post_name??"Toda la instalación"} · Versión {detail.version} · {instructionTime(detail.published_at)}</p><div className="instruction-body">{detail.body}</div></section>
 <div className="stat-grid"><div className="card stat"><span>Asignados actualmente</span><strong>{detail.current_expected}</strong></div><div className="card stat"><span>Asignados que confirmaron</span><strong>{detail.current_read}</strong></div><div className="card stat"><span>Recibos históricos de esta versión</span><strong>{detail.total_read}</strong></div></div>
 {manager&&latest&&<section className="card section-card instruction-card"><details><summary>{detail.active?"Publicar una revisión":"Reactivar con nueva versión"}</summary><InstructionEditor organization={org} site={detail.site_id} posts={[]} detail={detail}/></details>
 {detail.active&&<details><summary>Archivar consigna</summary><form action={archiveInstruction} className="form"><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={detail.site_id}/><input type="hidden" name="instruction" value={id}/><input type="hidden" name="expected" value={detail.current_revision_id}/><p className="muted">Dejará de aparecer en la PWA. Las versiones y lecturas se conservarán.</p><label className="check-label"><input name="confirm" type="checkbox" value="yes" required/>Confirmo archivar la consigna.</label><button className="secondary">Archivar</button></form></details>}</section>}
 <section className="card section-card"><h2>Confirmaciones · Versión {detail.version}</h2><p className="muted">La asignación es dinámica. Las confirmaciones de personal que ya no está asignado permanecen como históricas. Los asignados pendientes de una versión histórica no tienen una lectura actual pendiente.</p>
 {!receipts.length?<p className="muted">Sin personal asignado ni recibos registrados.</p>:<div className="table-wrap"><table className="admin-table"><thead><tr><th>Personal</th><th>Asignación actual</th><th>Confirmación</th></tr></thead><tbody>{receipts.slice(0,INSTRUCTION_PAGE_SIZE).map(r=><tr key={r.user_id}><td><strong>{r.display_name}</strong><small className="id-line">{r.employee_number}</small></td><td>{r.current_recipient?"Asignado":"Histórica"}</td><td>{r.acknowledged_at?<><span className="state-pill positive">Leída</span><small className="id-line">{instructionTime(r.acknowledged_at)}</small></>:<span className={"state-pill "+(latest&&detail.active?"warning":"neutral")}>{latest&&detail.active?"Pendiente":"Sin confirmación"}</span>}</td></tr>)}</tbody></table></div>}
 <PageLinks page={rPage} more={receipts.length>INSTRUCTION_PAGE_SIZE} url={n=>url(detail.revision_id,vPage,n)} label="Páginas de lecturas"/></section>
 <section className="card section-card"><h2>Historial de versiones</h2><ul className="admin-list">{revisions.slice(0,INSTRUCTION_PAGE_SIZE).map(v=><li key={v.revision_id}><Link className="nav-link" href={url(v.revision_id,vPage,1)} prefetch={false}>Versión {v.version} · {v.title}</Link><small>{instructionTime(v.published_at)}{v.is_current?" · Actual":""}</small></li>)}</ul><PageLinks page={vPage} more={revisions.length>INSTRUCTION_PAGE_SIZE} url={n=>url(detail.revision_id,n,rPage)} label="Páginas de versiones"/></section>
 </AdminShell>;
}
