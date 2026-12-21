import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageIntegrationDrafts,canReadIntegrationDrafts,validIntegrationMappings,buildMaintenanceReference} from "../../../../integrations.mjs";
import {ReconciliationForm} from "./reconciliation-form";
import {createSiteMapping,createAssetMapping} from "../actions";
export const dynamic="force-dynamic";
const messages:Record<string,string>={saved:"Mapeo local registrado. No se conectó QSS.",duplicate:"Ya existe el mapeo, la referencia o la solicitud entró en conflicto.",invalid:"Revisa las referencias sintéticas y confirma.",forbidden:"Activo no disponible en esta instalación, borrador archivado o módulo deshabilitado.",plant:"Primero registra la referencia de planta.",failed:"No se confirmó la operación. Consulta el catálogo."};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;draft?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canReadIntegrationDrafts(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(q.site)||!isUuid(q.draft))redirect("/account/integrations?status=invalid");
 const site=q.site,draft=q.draft,after=isUuid(q.after)?q.after:null;
 const href=(cursor?:string)=>"/account/integrations/mappings?"+new URLSearchParams({site,draft,...(cursor?{after:cursor}:{})});
 const r=await supabase.rpc("get_integration_mappings",{p_org:selected.id,p_site:site,p_draft:draft,p_after:after});
 if(r.error?.code==="42501")redirect("/account?status=forbidden");
 if(r.error?.code==="22023"&&after)redirect(href());
 if(r.error||!validIntegrationMappings(r.data))throw Error("Could not load mappings");
 const m=r.data,manager=canManageIntegrationDrafts(selected.role)&&!m.archived,p=m.site_mapping;
 const hidden=()=> <><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site}/><input type="hidden" name="draft" value={draft}/><input type="hidden" name="request" value={randomUUID()}/><input type="hidden" name="version" value="1"/></>;
 return <AdminShell title="Mapeo QSS" description={selected.name+" · "+m.draft_code} email={user.email??""}>
 <p><Link href={"/account/integrations?"+new URLSearchParams({site})} prefetch={false}>Volver a integraciones</Link></p>
 <p className="notice">Contrato v1 · Sandbox · Sin conexión. Usa sólo referencias inventadas para pruebas, no códigos remotos reales. Los mapeos son inmutables: para corregirlos, archiva el borrador y prepara otro.</p>
 {m.archived&&<p className="notice">Borrador archivado: historial de consulta, sin nuevos mapeos.</p>}
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status" className="notice">{messages[q.status]}</p>}
 <section className="card"><h2>Instalación y planta</h2>{p?<p>Referencia simulada: {p.plant_ref}</p>:manager?<form action={createSiteMapping} className="form">{hidden()}<label>Referencia de planta<input name="plant" required maxLength={32} pattern="SIM-PLANT-[A-Z0-9][A-Z0-9\-]{0,21}" placeholder="SIM-PLANT-01"/></label><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo que es una referencia ficticia.</label><button>Registrar planta</button></form>:<p>Sin mapeo.</p>}</section>
 {m.equipment_enabled&&<p><Link href={"/account/integrations/history?"+new URLSearchParams({site,draft})} prefetch={false}>Historial de reconciliaciones</Link></p>}
 {manager&&p&&m.equipment_enabled&&<ReconciliationForm key={draft} org={selected.id} site={site} draft={draft} plant={p.plant_ref} initialRequest={randomUUID()}/>}
 {!m.equipment_enabled?<p className="notice">Equipo y activos deshabilitado. No se muestran ni registran mapeos de activos.</p>:<><section className="card"><h2>Activos vinculados localmente</h2>{manager&&p&&<form action={createAssetMapping} className="form">{hidden()}<label>Código interno del activo registrado en esta instalación<input name="asset_code" required maxLength={32} placeholder="RADIO-01"/></label><label>Referencia de activo ficticia<input name="asset_ref" required maxLength={32} pattern="SIM-ASSET-[A-Z0-9][A-Z0-9\-]{0,21}" placeholder="SIM-ASSET-01"/></label><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo un mapeo local, sin conectar QSS.</label><button>Registrar activo</button></form>}</section>
 {!m.assets.length?<p className="muted">No hay activos mapeados en esta página.</p>:m.assets.slice(0,50).map(a=><article className="card" key={a.mapping_id}><h2>{a.asset_code} · {a.asset_ref}</h2>{a.retired&&<p className="notice">Activo retirado: sólo historial.</p>}{p&&!a.retired&&!m.archived&&<details><summary>Vista previa del contrato sintético v1</summary><pre>{JSON.stringify(buildMaintenanceReference(p.plant_ref,a.asset_ref),null,2)}</pre></details>}</article>)}
 <nav className="instruction-pagination" aria-label="Páginas de mapeos">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{m.assets.length>50&&<Link href={href(m.assets[49].mapping_id)} prefetch={false}>Siguiente</Link>}</nav></>}
 </AdminShell>;
}
