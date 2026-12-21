import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canViewTeamLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import {AdminShell} from "../../components/admin-shell";
import {HandoverCard,HandoverPhotos,HandoverSignatures,type HandoverRow,type PhotoStatus,type SignatureStatus,type MasterStatus} from "../../guard/handovers/shared";
import {MasterReportActions} from "./master";
import {evidenceKey} from "../../../lib/patrol-evidence-server";
export const dynamic="force-dynamic";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;page?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext();
 if(!selected||!canViewTeamLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const {data:sites,error}=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(error)throw Error("Could not load sites");
 const site=(sites??[]).find(s=>s.id===query.site)??sites?.[0];let rows:HandoverRow[]=[];
 if(site){const r=await supabase.rpc("list_shift_handovers",{p_org:selected.id,p_site:site.id,p_own:false,p_offset:(page-1)*20});if(r.error)throw Error("Could not load handovers");rows=r.data??[];}
 const photoResult=await supabase.rpc("list_handover_photo_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:false});
 if(photoResult.error)throw Error("Could not load handover photo status");
 const statuses=new Map(((photoResult.data??[]) as PhotoStatus[]).map(s=>[s.handover_id,s] as const)),configured=Boolean(evidenceKey());
 const signatureResult=await supabase.rpc("list_handover_signature_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:false});
 if(signatureResult.error)throw Error("Could not load handover signature status");
 const signatures=new Map(((signatureResult.data??[]) as SignatureStatus[]).map(s=>[s.handover_id,s] as const));
 const masterResult=await supabase.rpc("list_handover_master_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:false});
 if(masterResult.error)throw Error("Could not load master report status");
 const masters=new Map(((masterResult.data??[]) as MasterStatus[]).map(s=>[s.handover_id,s] as const));
 const href=(n:number)=>"/account/handovers?"+new URLSearchParams({site:site?.id??"",page:String(n)});
 return <AdminShell title="Entrega y recepción" description={selected.name+" · Seguimiento preliminar por instalación"} email={user.email??""}>{!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form className="shift-filters" method="get"><label>Instalación<select name="site" defaultValue={site.id}>{(sites??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 <div className="instruction-grid">{!rows.length?<p>No hay relevos registrados.</p>:rows.slice(0,20).map(row=><HandoverCard key={row.handover_id} row={row}><HandoverPhotos organization={selected.id} handover={row.handover_id} status={statuses.get(row.handover_id)} own={false} configured={configured} consolidated={Boolean(masters.get(row.handover_id)?.report)}/><HandoverSignatures status={signatures.get(row.handover_id)}/><MasterReportActions organization={selected.id} actor={user.id.toLowerCase()} handover={row.handover_id} ready={Boolean(masters.get(row.handover_id)?.ready)} report={masters.get(row.handover_id)?.report??null} configured={configured}/></HandoverCard>)}</div>
 <nav className="instruction-pagination" aria-label="Paginación de relevos">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav></>}</AdminShell>;
}
