import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../../lib/config";
import {loadContext} from "../../../../lib/context";
import {AdminShell} from "../../../components/admin-shell";
import {isUuid} from "../../../../identity.mjs";
import {canManageParcelPoints,validParcelCustody,parcelKindLabels,parcelConditionLabels,parcelCustodyLabels} from "../../../../parcels.mjs";
import type {ParcelCustody} from "../../../../parcels.mjs";
import {authorizeDelivery,revokeDelivery} from "./actions";
export const dynamic="force-dynamic";
const messages:Record<string,string>={invalid:"Revisa los datos y la confirmación.",saved:"Permiso emitido. Consulta el identificador y compártelo únicamente con el operador autorizado.",revoked:"Permiso revocado.",conflict:"La solicitud ya se registró con datos distintos.",unavailable:"El recibo tiene un permiso pendiente o ya registra entrega; revisa su estado.",failed:"No se confirmó la operación. Consulta el listado antes de reintentar."};
type Named={id:string;name:string};
export default async function Page({searchParams}:{searchParams:Promise<{site?:string;after?:string;status?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {selected,supabase,user}=await loadContext(),q=await searchParams;
 if(!selected||!canManageParcelPoints(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","parcels").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.from("sites").select("id,name").eq("organization_id",selected.id).order("name").order("id");
 if(r.error)throw Error("Could not load sites");
 const sites:Named[]=r.data??[],site=q.site===undefined?sites[0]:sites.find(s=>s.id===q.site),after=isUuid(q.after)?q.after:null;
 if(q.site!==undefined&&!site)redirect("/account?status=forbidden");
 let rows:ParcelCustody[]=[];
 if(site){
  const v=await supabase.rpc("list_parcel_custody",{p_org:selected.id,p_site:site.id,p_after:after});
  if(v.error?.code==="42501")redirect("/account?status=forbidden");
  if(v.error||!Array.isArray(v.data)||v.data.length>51||!v.data.every(validParcelCustody))throw Error("Could not load parcel custody");
  rows=v.data;
 }
 const href=(cursor?:string)=>"/account/parcels/custody?"+new URLSearchParams({site:site?.id??"",...(cursor?{after:cursor}:{})});
 return <AdminShell title="Custodia y entrega de paquetes" description={selected.name+" · Autorización administrativa"} email={user.email??""}>
 <p><Link href="/account/parcels" prefetch={false}>Volver a puntos de recepción</Link> · <Link href={"/account/parcels/history"+(site?"?"+new URLSearchParams({site:site.id}):"")} prefetch={false}>Historial y reportes</Link></p>
 <p className="notice">Estados derivados de recepciones y entregas declaradas. Verifica el destinatario por el procedimiento de la empresa; el permiso no certifica identidad, propiedad ni entrega física.</p>
 {typeof q.status==="string"&&Object.hasOwn(messages,q.status)&&<p role="status">{messages[q.status]}</p>}
 {!site?<p>No hay instalaciones disponibles.</p>:<>
 <section className="card"><form method="get" className="form"><label>Instalación<select name="site" defaultValue={site.id}>{sites.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label><button>Consultar</button></form></section>
 <section className="card"><h2>Recepciones registradas</h2>{!rows.length?<p>Sin recibos en esta página.</p>:rows.slice(0,50).map(v=><article className="card" key={v.receipt_id}>
 <h3>{parcelKindLabels[v.parcel_kind]} · {parcelCustodyLabels[v.state]}</h3><p>{v.post_name} · {parcelConditionLabels[v.observed_condition]} · Destino interno {v.destination_code}</p>
 <p>Recibo: <code>{v.receipt_id}</code></p>
 {v.authorization_id&&<p>Permiso: <code>{v.authorization_id}</code> · Vence {v.expires_at&&new Date(v.expires_at).toISOString().slice(0,19).replace("T"," ")} UTC</p>}
 {v.delivery_id&&<p>Entrega: <code>{v.delivery_id}</code> · {v.delivered_at&&new Date(v.delivered_at).toISOString().slice(0,19).replace("T"," ")} UTC</p>}
 {v.state==="received"&&<form action={authorizeDelivery} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="receipt" value={v.receipt_id}/><input type="hidden" name="request" value={randomUUID()}/><label>Vigencia (minutos)<input name="minutes" type="number" min={15} max={480} defaultValue={60} required/></label><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo autorizar administrativamente la entrega de este recibo en su puesto, conforme al procedimiento.</label><button>Autorizar entrega</button></form>}
 {(v.state==="authorized"||v.state==="expired")&&<form action={revokeDelivery} className="form"><input type="hidden" name="organization" value={selected.id}/><input type="hidden" name="site" value={site.id}/><input type="hidden" name="authorization" value={v.authorization_id??""}/><label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Confirmo revocar el permiso (incluido si venció).</label><button className="secondary">Revocar permiso</button></form>}
 </article>)}
 <nav className="instruction-pagination" aria-label="Páginas de recibos">{after&&<Link href={href()} prefetch={false}>Primera página</Link>}{rows.length>50&&<Link href={href(rows[49].receipt_id)} prefetch={false}>Siguiente</Link>}</nav></section>
 </>}
 </AdminShell>;
}
