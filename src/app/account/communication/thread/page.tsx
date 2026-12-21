import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {roleLabels} from "../../../../lib/labels";
import {AdminShell} from "../../../components/admin-shell";
import {canReadChannels,CHANNEL_KINDS} from "../../../../communication.mjs";
import {MessageForm} from "./form";
import {acknowledgeRead} from "./actions";
export const dynamic="force-dynamic";
type Message={message_id:string;body:string;sender_role:string;sent_at:string;mine:boolean;acknowledged_at:string|null;acknowledgment_count:number|null};
const statuses:Record<string,string>={read_saved:"Lectura confirmada.",invalid_read:"Confirma la lectura del mensaje.",read_failed:"No se confirmó el registro. Actualiza o reintenta la misma lectura."};
type Thread={channel_code:string;channel_kind:string;can_post:boolean;messages:Message[]};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;channel?:string;before?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadChannels(selected.role)||!isUuid(q.site)||!isUuid(q.channel))redirect("/account?status=forbidden");
 const site=q.site,channel=q.channel,before=isUuid(q.before)?q.before:null;
 const {data,error}=await supabase.rpc("read_communication_inbox_thread",{p_org:selected.id,p_site:site,p_channel:channel,p_before:before});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 if(error?.code==="22023")redirect("/account/communication/thread?"+new URLSearchParams({site,channel}));
 if(error||!data||!Array.isArray(data.messages))throw Error("Could not load channel messages");
 const thread:Thread=data,rows=thread.messages;
 const href=(cursor?:string)=>"/account/communication/thread?"+new URLSearchParams({site,channel,...(cursor?{before:cursor}:{})});
 return <AdminShell title={thread.channel_code} description={selected.name+" · "+(CHANNEL_KINDS[thread.channel_kind]??"Canal interno")} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/communication?"+new URLSearchParams({site})} prefetch={false}>Canales</Link><a className="nav-link" href={href()}>Actualizar mensajes</a></nav>
 <p className="notice">Consulta manual. La lectura requiere confirmación explícita; no hay notificaciones, entrega garantizada ni atención de emergencias.</p>
 {typeof q.status==="string"&&Object.hasOwn(statuses,q.status)&&<p role="status" className="notice">{statuses[q.status]}</p>}
 {!before&&thread.can_post&&<MessageForm key={selected.id+":"+channel} organization={selected.id} site={site} channel={channel} request={randomUUID()} refreshHref={href()}/>}
 {!thread.can_post&&<p className="muted">Este canal es de consulta para tu rol.</p>}
 {!rows.length?<p className="muted">No hay mensajes en esta página.</p>:rows.slice(0,50).map(m=><article className="card" key={m.message_id}><div className="split-title"><strong>{m.mine?"Tú":roleLabels[m.sender_role]??"Colaborador"}</strong><small>{new Date(m.sent_at).toISOString()}</small></div><p style={{whiteSpace:"pre-wrap",overflowWrap:"anywhere"}}>{m.body}</p>
 {m.acknowledgment_count!==null&&<p className="muted">{m.acknowledgment_count} confirmaciones registradas · sin lista de destinatarios</p>}
 {!m.mine&&(m.acknowledged_at?<p className="muted">Lectura confirmada: {new Date(m.acknowledged_at).toISOString()}</p>:<form action={acknowledgeRead} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site}/><input type="hidden" name="channel" value={channel}/><input type="hidden" name="message" value={m.message_id}/><input type="hidden" name="before" value={before??""}/><button className="secondary" name="confirm" value="yes">Confirmar lectura</button></form>)}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de mensajes">{before&&<Link href={href()} prefetch={false}>Más recientes</Link>}{rows.length>50&&<Link href={href(rows[49].message_id)} prefetch={false}>Mensajes anteriores</Link>}</nav></AdminShell>;
}
