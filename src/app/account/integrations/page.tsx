import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {AdminShell} from "../../components/admin-shell";
import {canManageIntegrationDrafts,canReadIntegrationDrafts,validIntegrationCode,validIntegrationDraft} from "../../../integrations.mjs";
import type {IntegrationDraft} from "../../../integrations.mjs";
import {createDraft,archiveDraft} from "./actions";
export const dynamic="force-dynamic";
type Site={id:string;name:string};
const messages:Record<string,string>={invalid:"Revisa el código y confirma el alcance sandbox.",duplicate:"Ya existe un borrador QSS abierto en esta instalación o el código/solicitud entró en conflicto.",saved:"Borrador local registrado. QSS no está conectado.",archived:"Borrador archivado.",failed:"No se confirmó la operación. Consulta el catálogo."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadIntegrationDrafts(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","integrations").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Site[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=validIntegrationCode(q.after)?q.after:null,manager=canManageIntegrationDrafts(selected.role);
 let rows:IntegrationDraft[]=[];
 if(site){
  const d=await supabase.rpc("list_integration_drafts",{p_org:selected.id,p_site:site.id,p_after:after});
  if(d.error?.code==="42501")redirect("/account?status=forbidden");
  if(d.error||!Array.isArray(d.data)||!d.data.every(validIntegrationDraft))throw Error("Could not load integration drafts");rows=d.data;
 }
 const href=(cursor?:string)=>"/account/integrations?"+new URLSearchParams({site:site?.id??"",...(cursor?{after:cursor}:{})});
 return <AdminShell title="Integraciones · Sin conexión" description={selected.name+" · Borradores locales QSS"} email={user.email??""}>
 <p className="notice">QSS es independiente. Este catálogo sólo registra borradores locales: no conecta sistemas, no intercambia datos, no solicita credenciales ni crea órdenes de trabajo.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site?.id??""} required><option value="" disabled>Seleccionar</option>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button className="secondary">Consultar</button></form></section>
 {manager&&site&&<section className="card"><h2>Preparar borrador QSS</h2><form action={createDraft} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="provider" value="qss"/><input type="hidden" name="purpose" value="maintenance_reference"/><input type="hidden" name="mode" value="sandbox"/>
 <label>Código interno<input name="code" required maxLength={32} pattern="[A-Za-z0-9][A-Za-z0-9\-]{0,31}" placeholder="QSS-01"/></label><p>Alcance previsto: referencia de activos y mantenimiento. Un borrador abierto por instalación.</p>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo preparar sólo un borrador sin conexión.</label><button>Crear borrador</button></form></section>}
 {!rows.length?<p className="muted">No hay borradores en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.draft_id}><h2>{v.integration_code} · QSS</h2><p>{v.archived_at?"Archivado":"Borrador"} · Sin conexión · Sandbox</p><p>Referencia de activos y mantenimiento</p><p>Creado: {v.created_at}</p>
 {site&&<Link href={"/account/integrations/mappings?"+new URLSearchParams({site:site.id,draft:v.draft_id})} prefetch={false}>Mapeo y contrato de datos</Link>}
 {manager&&site&&!v.archived_at&&<form action={archiveDraft} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="draft" value={v.draft_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo archivar definitivamente el borrador.</label><button className="secondary">Archivar</button></form>}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de borradores">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].integration_code)} prefetch={false}>Siguiente</Link>}</nav>
 </AdminShell>;
}
