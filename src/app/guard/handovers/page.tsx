import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {instructionPage} from "../../../instructions.mjs";
import type {ShiftOption} from "../logbook/shared";
import {HandoverCard,HandoverPhotos,HandoverSignatures,handoverTime,type HandoverRow,type PhotoStatus,type SignatureStatus,type MasterStatus} from "./shared";
import {HandoverPhotoCapture} from "./photo";
import {HandoverSignatureCapture} from "./signature";
import {evidenceKey} from "../../../lib/patrol-evidence-server";
import {prepareHandover,acknowledgeHandover} from "./actions";
export const dynamic="force-dynamic";
export const metadata={title:"Relevos | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
type Candidate={shift_id:string;display_name:string;starts_at:string;ends_at:string};
const messages:Record<string,string>={saved:"Movimiento confirmado.",stale:"El turno o relevo cambió. Consulta de nuevo.",invalid:"Revisa los turnos.",selection:"Cambió la empresa seleccionada.",failed:"No se pudo confirmar. Consulta el historial antes de reintentar."};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string;page?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected,user}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const query=await searchParams,page=instructionPage(query.page);
 const [options,history]=await Promise.all([supabase.rpc("list_logbook_shift_options",{p_org:selected.id}),supabase.rpc("list_shift_handovers",{p_org:selected.id,p_site:null,p_own:true,p_offset:(page-1)*20})]);
 if(options.error||history.error)throw Error("Could not load handovers");
 const shifts=(options.data??[]) as ShiftOption[],rows=(history.data??[]) as HandoverRow[],shift=shifts.find(x=>x.shift_id===query.shift)??shifts[0];
 const photoResult=await supabase.rpc("list_handover_photo_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:true});
 if(photoResult.error)throw Error("Could not load handover photo status");
 const statuses=new Map(((photoResult.data??[]) as PhotoStatus[]).map(s=>[s.handover_id,s] as const)),configured=Boolean(evidenceKey()),actor=user.id.toLowerCase();
 const signatureResult=await supabase.rpc("list_handover_signature_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:true});
 if(signatureResult.error)throw Error("Could not load handover signature status");
 const signatures=new Map(((signatureResult.data??[]) as SignatureStatus[]).map(s=>[s.handover_id,s] as const));
 const masterResult=await supabase.rpc("list_handover_master_status",{p_org:selected.id,p_handovers:rows.slice(0,20).map(r=>r.handover_id),p_own:true});
 if(masterResult.error)throw Error("Could not load master report status");
 const masters=new Map(((masterResult.data??[]) as MasterStatus[]).map(s=>[s.handover_id,s] as const));
 let candidates:Candidate[]=[];
 if(shift){const r=await supabase.rpc("list_handover_candidates",{p_org:selected.id,p_outgoing:shift.shift_id});if(r.error)throw Error("Could not load candidates");candidates=r.data??[];}
 const href=(n:number)=>"/guard/handovers?"+new URLSearchParams({shift:shift?.shift_id??"",page:String(n)});
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main"><h1>Entrega y recepción</h1><p className="muted">{selected.name} · Relevo preliminar en línea</p>
 {query.status&&Object.hasOwn(messages,query.status)&&<p role="status" className="notice">{messages[query.status]}</p>}
 <section className="card"><h2>Preparar relevo</h2>{!shift?<p>No tienes un turno activo confirmado.</p>:<>
 <form className="form" method="get"><label>Turno saliente<select name="shift" defaultValue={shift.shift_id}>{shifts.map(x=><option key={x.shift_id} value={x.shift_id}>{x.site_name} · {x.post_name}</option>)}</select></label><button>Consultar candidatos</button></form>
 {candidates.length?<form className="form" action={prepareHandover}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="outgoing" value={shift.shift_id}/><label>Operador entrante<select name="incoming" required>{candidates.map(x=><option key={x.shift_id} value={x.shift_id}>{x.display_name} · {handoverTime(x.starts_at)}</option>)}</select></label><p className="hint">No modifica la asistencia ni cierra tu turno.</p><button>Preparar relevo</button></form>:<p>No hay candidatos disponibles en la ventana de relevo.</p>}</>}</section>
 <h2>Mis relevos</h2>{!rows.length?<p>No hay relevos registrados.</p>:rows.slice(0,20).map(row=>{const status=statuses.get(row.handover_id),side=status?.own_side,canUpload=side==="outgoing"?!status?.outgoing_photo&&shifts.some(s=>s.shift_id===row.outgoing_shift_id):side==="incoming"?!status?.incoming_photo&&shifts.some(s=>s.shift_id===row.incoming_shift_id):false;const sig=signatures.get(row.handover_id),canSign=Boolean(sig)&&(side==="outgoing"?status?.outgoing_photo&&!sig?.outgoing_signed_at&&shifts.some(s=>s.shift_id===row.outgoing_shift_id):side==="incoming"?status?.incoming_photo&&row.received_at&&!sig?.incoming_signed_at&&shifts.some(s=>s.shift_id===row.incoming_shift_id):false);return <HandoverCard key={row.handover_id} row={row}><HandoverPhotos organization={selected.id} handover={row.handover_id} status={status} own={true} configured={configured} consolidated={Boolean(masters.get(row.handover_id)?.report)}/>{side&&canUpload&&<HandoverPhotoCapture key={row.handover_id+side} organization={selected.id} actor={actor} handover={row.handover_id} side={side} configured={configured}/>}{!row.received_at&&shifts.some(s=>s.shift_id===row.incoming_shift_id)&&<form className="form" action={acknowledgeHandover}><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="incoming" value={row.incoming_shift_id}/><input type="hidden" name="handover" value={row.handover_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo recepción preliminar del registro, sin firma.</label><button>Confirmar recepción</button></form>}<HandoverSignatures status={sig}/>{side&&canSign&&<HandoverSignatureCapture key={row.handover_id+side+"signature"} organization={selected.id} actor={actor} handover={row.handover_id} side={side} configured={configured}/>}{masters.get(row.handover_id)?.report&&<p className="notice">Informe maestro consolidado. Consulta el PDF mediante supervisión autorizada.</p>}</HandoverCard>})}
 <nav className="instruction-pagination" aria-label="Paginación de relevos">{page>1&&<Link href={href(page-1)} prefetch={false}>Anterior</Link>}{rows.length>20&&page<5000&&<Link href={href(page+1)} prefetch={false}>Siguiente</Link>}</nav>
 </div></main>;
}
