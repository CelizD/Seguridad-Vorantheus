import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {canManageGoodsCatalog,validGoodsAuthorization,movementDirectionLabels,movementDocumentLabels} from "../../../../goods.mjs";
import type {GoodsAuthorization} from "../../../../goods.mjs";
import {createAuthorization,revokeAuthorization} from "./actions";
export const dynamic="force-dynamic";
type Named={id:string;name:string};
const messages:Record<string,string>={invalid:"Revisa los datos y la confirmación.",saved:"Pase administrativo registrado. Comparte el identificador sólo con el operador autorizado.",revoked:"Pase revocado.",unavailable:"Referencia retirada, consumida o no disponible.",conflict:"La solicitud contiene datos diferentes a los ya registrados.",failed:"No se confirmó la operación. Consulta el listado antes de repetir."};
const states={available:"Vigente",expired:"Vencido",revoked:"Revocado",consumed:"Consumido",unavailable:"Referencia retirada"};
const units={piece:"pieza(s)",box:"caja(s)",pallet:"tarima(s)"};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageGoodsCatalog(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Named[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site);
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:GoodsAuthorization[]=[],posts:Named[]=[];
 if(site){
  const [v,p]=await Promise.all([supabase.rpc("list_goods_authorizations",{p_org:selected.id,p_site:site.id}),supabase.from("posts").select("id,name").eq("organization_id",selected.id).eq("site_id",site.id).order("name").order("id")]);
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||p.error||!Array.isArray(v.data)||v.data.length>50||!v.data.every(validGoodsAuthorization))throw Error("Could not load authorizations");
  rows=v.data;posts=p.data??[];
 }
 return <AdminShell title="Pases administrativos de bienes" description={selected.name+" · Un solo uso"} email={user.email??""}>
 <Link href={"/account/goods"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Volver al catálogo</Link>
 <p className="notice">Pase limitado a un puesto y a una observación exacta. No abre barreras, no verifica el documento ni reemplaza procedimientos humanos.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status">{messages[q.status]}</p>}
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 {posts.length>0?<section className="card"><h2>Emitir pase</h2><form action={createAuthorization} className="form">
 <input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="request" value={randomUUID()}/>
 <label>Puesto<select name="post">{posts.map(p=><option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
 <label>Código de referencia<input name="code" required maxLength={32}/></label><label>Dirección<select name="direction"><option value="entry">Entrada</option><option value="exit">Salida</option></select></label>
 <label>Cantidad en unidad de catálogo<input name="quantity" type="number" min={1} max={100000} step={1} required defaultValue={1}/></label>
 <label>Tipo de documento<select name="document_kind"><option value="delivery_note">Remisión</option><option value="dispatch_note">Nota de salida</option><option value="internal_pass">Pase interno</option></select></label>
 <label>Folio interno<input name="document_ref" required maxLength={32}/></label><label>Vigencia en minutos (15–480)<input name="minutes" type="number" min={15} max={480} step={1} defaultValue={60} required/></label>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo el pase administrativo para esta referencia, puesto y documento, conforme al procedimiento de la empresa.</label><button>Emitir pase</button></form></section>:<p>No hay puestos disponibles.</p>}
 <h2>Últimos 50 pases</h2>
 {!rows.length?<p>Sin pases registrados.</p>:rows.map(a=><article className="card" key={a.authorization_id}><h3>{a.item_code} · {states[a.state]}</h3><p>{a.post_name} · {a.item_label} · {movementDirectionLabels[a.direction]} · {a.quantity} {units[a.unit]}</p><p>{movementDocumentLabels[a.document_kind]} · {a.document_ref}</p><p>Vence: {new Date(a.expires_at).toISOString().replace("T"," ").slice(0,19)} UTC</p><p>Identificador: <code>{a.authorization_id}</code></p>{a.movement_id&&<p>Recibo vinculado: <code>{a.movement_id}</code></p>}{a.state==="available"&&<form action={revokeAuthorization} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="authorization" value={a.authorization_id}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Revocar definitivamente.</label><button className="secondary">Revocar</button></form>}</article>)}
 </>}
 </AdminShell>;
}
