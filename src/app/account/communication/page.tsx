import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canManageChannels,canReadChannels,validChannelCode,CHANNEL_KINDS,pendingReadLabel} from "../../../communication.mjs";
import {createChannel,archiveChannel} from "./actions";
export const dynamic="force-dynamic";
type Site={id:string;name:string};
type Channel={channel_id:string;channel_code:string;channel_kind:string;created_at:string;archived_at:string|null;pending_count:number|null};
const messages:Record<string,string>={invalid:"Revisa los datos del canal.",duplicate:"El código ya existe o la solicitud entró en conflicto.",saved:"Canal creado.",archived:"Canal archivado.",failed:"No se confirmó la operación. Actualiza el catálogo."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadChannels(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","communication").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=validChannelCode(q.after)?q.after:null,manager=canManageChannels(selected.role);
 let rows:Channel[]=[];
 if(site){
  const d=await supabase.rpc("list_communication_inbox",{p_org:selected.id,p_site:site.id,p_after:after});
  if(d.error?.code==="42501")redirect("/account?status=forbidden");
  if(d.error)throw Error("Could not load channels");rows=d.data??[];
 }
 const href=(cursor?:string)=>"/account/communication?"+new URLSearchParams({site:site?.id??"",...(cursor?{after:cursor}:{})});
 return <AdminShell title="Comunicación" description={selected.name+" · Bandeja de canales internos"} email={user.email??""}>
 {site&&<nav className="section-nav"><Link className="nav-link" href={"/account/communication/history?"+new URLSearchParams({site:site.id})} prefetch={false}>Historial de comunicación</Link></nav>}
 <p className="notice">Los pendientes son mensajes de otras personas aún sin tu confirmación. No se marcan por abrir el canal.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required><option value="" disabled>Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button className="secondary">Consultar</button></form></section>
 {manager&&site&&<section className="card"><h2>Crear canal</h2><form action={createChannel} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/><label>Código interno<input name="code" required maxLength={32} pattern="[A-Za-z0-9][A-Za-z0-9\-]{0,31}" placeholder="OPERACIONES-1"/></label><label>Tipo<select name="kind" required defaultValue=""><option value="" disabled>Seleccionar</option>{Object.entries(CHANNEL_KINDS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><button>Crear canal</button></form></section>}
 {!rows.length?<p className="muted">No hay canales en esta página.</p>:rows.slice(0,50).map(c=><article className="card" key={c.channel_id}><h2>{c.channel_code}</h2><p>{CHANNEL_KINDS[c.channel_kind]} · {c.archived_at?"Archivado":"Activo"}</p>{!c.archived_at&&pendingReadLabel(c.pending_count)!==null&&<p className="muted">Pendientes de confirmar: {pendingReadLabel(c.pending_count)}</p>}{site&&!c.archived_at&&<p><Link href={"/account/communication/thread?"+new URLSearchParams({site:site.id,channel:c.channel_id})} prefetch={false}>Abrir mensajes</Link></p>}{manager&&site&&!c.archived_at&&<form action={archiveChannel} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="channel" value={c.channel_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo archivar definitivamente el canal.</label><button className="secondary">Archivar</button></form>}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de canales">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].channel_code)} prefetch={false}>Siguiente</Link>}</nav></AdminShell>;
}
