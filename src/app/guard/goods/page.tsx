import Link from "next/link";
import {redirect} from "next/navigation";
import {randomUUID} from "node:crypto";
import {authConfig} from "../../../lib/config";
import {loadContext} from "../../../lib/context";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validGoodsMovementAccess,movementDirectionLabels,movementDocumentLabels} from "../../../goods.mjs";
import type {GoodsMovementAccess} from "../../../goods.mjs";
import type {ShiftOption} from "../logbook/shared";
import {GoodsMovementForm} from "./movement-form";
import {GoodsAuthorizationForm} from "./authorization-form";
export const dynamic="force-dynamic";
export const metadata={title:"Movimientos de bienes | Seguridad Vorantheus",manifest:"/guard-assets/manifest.webmanifest"};
const units={piece:"pieza(s)",box:"caja(s)",pallet:"tarima(s)"};
export default async function Page({searchParams}:{searchParams:Promise<{shift?:string}>}){
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext(),q=await searchParams;
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 const m=await supabase.from("organization_modules").select("enabled").eq("organization_id",selected.id).eq("module_key","asset_goods").maybeSingle();
 if(m.error||m.data?.enabled!==true)redirect("/account?status=forbidden");
 const r=await supabase.rpc("list_logbook_shift_options",{p_org:selected.id});
 if(r.error)throw Error("Could not load shifts");
 const shifts=(r.data??[]) as ShiftOption[],shift=q.shift===undefined?shifts[0]:shifts.find(s=>s.shift_id===q.shift);
 if(q.shift!==undefined&&!shift)redirect("/guard");
 let rows:GoodsMovementAccess[]=[];
 if(shift){
  const v=await supabase.rpc("list_shift_goods_movement_access",{p_org:selected.id,p_shift:shift.shift_id});
  if(v.error?.code==="42501")redirect("/guard");
  if(v.error||!Array.isArray(v.data)||v.data.length>20||!v.data.every(validGoodsMovementAccess))throw Error("Could not load movement receipts");
  rows=v.data;
 }
 return <main className="guard-shell"><header className="guard-header"><div className="brand"><span className="brand-mark">V</span>Seguridad Vorantheus</div><Link href="/guard" className="guard-link" prefetch={false}>Operación</Link></header><div className="guard-main">
 <h1>Movimientos de bienes</h1><p className="muted">{selected.name} · Requiere conexión</p><p className="notice">Entradas y salidas observadas, no autorización de acceso ni cálculo de existencias. Aplica el procedimiento del puesto.</p>
 {shifts.length>0&&<section className="card"><form method="get" className="form"><label>Turno<select name="shift" defaultValue={shift?.shift_id??""} required>{shifts.map(s=><option key={s.shift_id} value={s.shift_id}>{s.site_name} · {s.post_name}</option>)}</select></label><button>Consultar turno</button></form></section>}
 {!shift?<p>No tienes turno abierto con entrada confirmada.</p>:<>
 <GoodsAuthorizationForm key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id}/>
 <GoodsMovementForm key={selected.id+":"+shift.shift_id} organization={selected.id} shift={shift.shift_id} request={randomUUID()}/>
 <h2>Mis últimos movimientos de este turno (hasta 20)</h2>
 {!rows.length?<p className="muted">Sin registros.</p>:rows.map(v=><article className="card instruction-card" key={v.movement_id}><h3>{movementDirectionLabels[v.direction]} · {v.item_code}</h3><p>{v.item_label} · {v.quantity} {units[v.unit]}</p><p>{v.authorization_id?"Vinculado a pase administrativo":"Observación sin pase vinculado"}</p><p>{movementDocumentLabels[v.document_kind]}{v.document_ref?" · "+v.document_ref:""}</p><small>{new Date(v.recorded_at).toISOString().replace("T"," ").slice(0,19)} UTC · {v.movement_id}</small></article>)}
 </>}
 </div></main>;
}
