import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../../lib/config";
import {loadContext} from "../../../../../lib/context";
import {isUuid} from "../../../../../identity.mjs";
import {VISITOR_PURPOSES} from "../../../../../visitors.mjs";
import {AdminShell} from "../../../../components/admin-shell";
import {IssueCard} from "./issue";
import {revokeInvitation} from "./actions";
export const dynamic="force-dynamic";
type Invite={invitation_id:string;ordinal:number;issued_at:string;revoked_at:string|null;state:string};
type Detail={preregistration_id:string;visitor_name:string;purpose:string;starts_at:string;ends_at:string;time_zone:string;state:string;invitations:Invite[]};
const states:Record<string,string>={planned:"Programada",active:"En ventana",expired:"Vencida",cancelled:"Cancelada",arrived:"Llegada registrada",revoked:"Revocada",issued:"Emitida"};
const messages:Record<string,string>={revoked:"Invitación revocada.",invalid:"Solicitud inválida.",failed:"No se pudo confirmar la revocación."};
const format=(v:string,z:string)=>new Date(v).toLocaleString("es-MX",{timeZone:z,dateStyle:"short",timeStyle:"short"});
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;id?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!["owner","admin","supervisor"].includes(selected.role)||!isUuid(q.site)||!isUuid(q.id))redirect("/account?status=forbidden");
 const org=selected.id,site=q.site,id=q.id,manager=selected.role!=="supervisor";
 const r=await supabase.rpc("get_visitor_invitation_history",{p_org:org,p_site:site,p_preregistration:id});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");if(r.error)throw Error("Could not load invitations");
 const d:Detail=r.data;if(!d||d.preregistration_id!==id||!Array.isArray(d.invitations))throw Error("Invalid invitation history");
 return <AdminShell title="Invitaciones de visitante" description={selected.name} email={user.email??""}><Link className="nav-link" href={"/account/visitors/preregistration?site="+site}>Volver a prerregistros</Link>
 {q.status&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><h2>{d.visitor_name}</h2><p>{VISITOR_PURPOSES[d.purpose]} · {states[d.state]}</p><p>{format(d.starts_at,d.time_zone)} – {format(d.ends_at,d.time_zone)} · {d.time_zone}</p></section>
 {manager&&<IssueCard key={org+":"+id} organization={org} site={site} preregistration={id} request={randomUUID()} allowed={["planned","active"].includes(d.state)&&d.invitations.length<10&&!d.invitations.some(i=>i.state==="issued")}/>}
 <section className="card"><h2>Historial de emisión</h2>{!d.invitations.length&&<p>No hay invitaciones emitidas.</p>}{d.invitations.map(i=><article key={i.invitation_id} className="shift-card"><strong>Invitación {i.ordinal} · {states[i.state]}</strong><p>{format(i.issued_at,d.time_zone)} · {d.time_zone}</p>{i.revoked_at&&<p>Revocada: {format(i.revoked_at,d.time_zone)}</p>}{manager&&!i.revoked_at&&d.state!=="arrived"&&<form className="form" action={revokeInvitation}><input type="hidden" name="organization" value={org}/><input type="hidden" name="site" value={site}/><input type="hidden" name="preregistration" value={id}/><input type="hidden" name="invitation" value={i.invitation_id}/><label><input type="checkbox" name="confirm" value="yes" required/> Confirmo revocar la referencia</label><button className="secondary">Revocar</button></form>}</article>)}
 <a className="nav-link" href={"/account/visitors/preregistration/invitations?"+new URLSearchParams({site,id})}>Actualizar historial (se pierde el código mostrado)</a></section></AdminShell>;
}
