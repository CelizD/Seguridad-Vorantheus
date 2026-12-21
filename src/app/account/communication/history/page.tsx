import Link from "next/link";
import {redirect} from "next/navigation";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {canReadChannels,canManageChannels,CHANNEL_KINDS} from "../../../../communication.mjs";
import {defaultCommunicationHistoryRange,validCommunicationHistoryFilters,validCommunicationHistory,HISTORY_STATES,HISTORY_SCOPES,type CommunicationHistory} from "../../../../communication-history.mjs";
import {AdminShell} from "../../../components/admin-shell";
export const dynamic="force-dynamic";
const utc=(s:string)=>new Date(s).toISOString().slice(0,19).replace("T"," ")+" UTC";
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;from?:string;until?:string;kind?:string;state?:string;scope?:string;before?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,user,supabase}=await loadContext(),q=await searchParams;
 if(!selected||!canReadChannels(selected.role))redirect("/account?status=forbidden");
 const org=selected.id,manager=canManageChannels(selected.role);
 const module=await supabase.from("organization_modules").select("enabled").eq("organization_id",org).eq("module_key","communication").maybeSingle();
 if(module.error||module.data?.enabled!==true)redirect("/account?status=forbidden");
 const sites=await supabase.from("sites").select("id,name").eq("organization_id",org).order("name").order("id");
 if(sites.error)throw Error("Could not load sites");
 const site=q.site===undefined?sites.data?.[0]:sites.data?.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 const defaults=defaultCommunicationHistoryRange(),from=q.from??defaults.from,until=q.until??defaults.until,kind=q.kind||null,state=q.state??"active",scope=q.scope??"personal",before=q.before??null;
 const valid=validCommunicationHistoryFilters(selected.role,from,until,kind,state,scope,before);
 let history:CommunicationHistory|null=null,invalidCursor=false;
 if(site&&valid){
  const r=await supabase.rpc("list_communication_history",{p_org:org,p_site:site.id,p_from:from,p_until:until,p_kind:kind,p_state:state,p_scope:scope,p_before:before});
  if(r.error?.code==="42501")redirect("/account?status=forbidden");
  if(r.error?.code==="22023")invalidCursor=true;
  else {if(r.error||!validCommunicationHistory(r.data,org,site.id,from,until,kind,state,scope))throw Error("Could not load communication history");history=r.data;}
 }
 const href=(cursor?:string)=>"/account/communication/history?"+new URLSearchParams({site:site?.id??"",from,until,kind:kind??"",state,scope,...(cursor?{before:cursor}:{})});
 return <AdminShell title="Historial de comunicación" description={selected.name+" · Consulta de metadatos"} email={user.email??""}>
 <nav className="section-nav"><Link className="nav-link" href={"/account/communication"+(site?"?site="+site.id:"")} prefetch={false}>Bandeja de canales</Link></nav>
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{(sites.data??[]).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
 <label>Desde (UTC)<input type="date" name="from" required defaultValue={from}/></label><label>Hasta, sin incluir (UTC)<input type="date" name="until" required defaultValue={until}/></label>
 <label>Tipo de canal<select name="kind" defaultValue={kind??""}><option value="">Todos</option>{Object.entries(CHANNEL_KINDS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
 {manager?<><label>Ámbito<select name="scope" defaultValue={scope}>{Object.entries(HISTORY_SCOPES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label><label>Estado del canal<select name="state" defaultValue={state}>{Object.entries(HISTORY_STATES).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label></>:<><p className="muted">Tu actividad en canales activos de la instalación.</p><input type="hidden" name="scope" value="personal"/><input type="hidden" name="state" value="active"/></>}
 <p className="hint">Periodo de envío de hasta 31 días. No se muestran cuerpos de mensajes, identidades ni acuses individuales de otras personas. La consulta queda auditada.</p><button>Consultar</button></form></section>
 {!valid&&<p role="alert" className="notice">Filtros inválidos o fuera de tu ámbito.</p>}
 {invalidCursor&&<p role="alert" className="notice">El punto de paginación ya no está disponible. <Link href={href()} prefetch={false}>Volver a la primera página</Link>.</p>}
 {history&&<section className="card"><h2>{HISTORY_SCOPES[history.scope]}</h2><p className="muted">Consulta: {utc(history.as_of)} · El estado y los acuses reflejan la consulta actual.</p>
 {!history.rows.length?<p>No hay resultados.</p>:history.rows.slice(0,50).map(m=><article key={m.message_id} className="shift-card"><strong>{m.channel_code} · {CHANNEL_KINDS[m.channel_kind]}</strong><p>{m.archived?"Archivado":"Activo"} · Registro: {utc(m.sent_at)}</p>{m.mine?<p>Publicado por ti</p>:m.acknowledged_at?<p>Confirmado por ti: {utc(m.acknowledged_at)}</p>:<p>Registro de la instalación</p>}
 <small>Referencia: {m.message_id}</small>{!m.archived&&<p><Link href={"/account/communication/thread?"+new URLSearchParams({site:site.id,channel:m.channel_id})} prefetch={false}>Abrir canal activo</Link></p>}</article>)}
 <nav className="section-nav" aria-label="Paginación del historial">{before&&<Link href={href()} prefetch={false}>Primera página</Link>}{history.rows.length>50&&<Link href={href(history.rows[49].message_id)} prefetch={false}>Siguiente</Link>}</nav></section>}
 </>}</AdminShell>;
}
