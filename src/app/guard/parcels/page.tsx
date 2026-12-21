import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validParcelReceipt,parcelKindLabels,parcelConditionLabels,parcelDocumentLabels} from "../../../parcels.mjs";
import type {ParcelReceipt} from "../../../parcels.mjs";
import type {ShiftOption} from "../logbook/shared";
import {ParcelReceiptForm} from "./receipt-form";
import {ParcelDeliveryForm} from "./delivery-form";
export const dynamic="force-dynamic";
export const metadata={title:"Recepción de paquetes | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","parcels").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});
 if(r.error)throw Error("Could not load shifts");
 const shifts=(r.data??[]) as ShiftOption[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift);
 if(q.shift!==undefined&&!shift)redirect("/guard");
 let rows:ParcelReceipt[]=[],enabled=false;
 if(shift){
  const [v,p]=await Promise.all([supabase.rpc("list_shift_parcel_receipts",{p_org:selected.id,p_shift:shift.shift_id}),supabase.rpc("can_receive_parcels",{p_org:selected.id,p_shift:shift.shift_id})]);
  if(v.error?.code==="42501"||p.error?.code==="42501")redirect("/guard");
  if(v.error||p.error||typeof p.data!=="boolean"||!Array.isArray(v.data)||v.data.length>20||!v.data.every(validParcelReceipt))throw Error("Could not load parcel receipts");
  rows=v.data;enabled=p.data;
 }
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main">
 <h1>Recepción de paquetes</h1><p className="muted">{selected.name} · Requiere conexión</p><p className="notice">Registra un paquete por recibo. La recepción observada no acredita propiedad, contenido ni entrega al destinatario.</p>
 {shifts.length>0&&<section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift?.shift_id??""} required>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar turno</button></form></section>}
 {!shift?<p>No tienes turno abierto con entrada confirmada.</p>:<>
 <ParcelReceiptForm key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id} request={randomUUID()} enabled={enabled}/>
 <ParcelDeliveryForm key={selected.id+":"+shift.shift_id+":delivery"} organization={selected.id} shift={shift.shift_id}/>
 <h2>Mis últimas recepciones de este turno (hasta 20)</h2>
 {!rows.length?<p className="muted">Sin registros.</p>:rows.map(v=><article className="card instruction-card" key={v.receipt_id}><h3>{parcelKindLabels[v.parcel_kind]} · {parcelConditionLabels[v.observed_condition]}</h3><p>Destino interno: {v.destination_code}</p><p>{parcelDocumentLabels[v.document_kind]}{v.document_ref?" · "+v.document_ref:""}</p><small>{new Date(v.recorded_at).toISOString().replace("T"," ").slice(0,19)} UTC · {v.receipt_id}</small></article>)}
 </>}
 </div></main>;
}
