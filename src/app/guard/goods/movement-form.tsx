"use client";
import {useActionState,useState} from "react";
import {movementDirectionLabels,movementDocumentLabels,movementDirections,movementDocumentKinds} from "../../../goods.mjs";
import type {GoodsDirection,GoodsDocumentKind} from "../../../goods.mjs";
import {recordMovement,type GoodsMovementState} from "./actions";
const initial:GoodsMovementState={status:"idle"};
const messages:Record<string,string>={invalid:"Revisa los datos y la confirmación.",forbidden:"El turno o los permisos no están disponibles.",unavailable:"El turno o la referencia no está disponible. Verifica el código con tu supervisor.",conflict:"La solicitud ya se registró con otros datos. Consulta los registros recientes antes de crear una nueva.",failed:"No se confirmó la recepción. Reintenta sin cambiar los datos ni recargar la página."};
export function GoodsMovementForm({organization,shift,request}:{organization:string;shift:string;request:string}){
 const [state,action,pending]=useActionState(recordMovement,initial);
 const [requestKey]=useState(request),[code,setCode]=useState(""),[direction,setDirection]=useState<GoodsDirection>("entry"),[quantity,setQuantity]=useState("1"),[kind,setKind]=useState<GoodsDocumentKind>("none"),[ref,setRef]=useState(""),[confirm,setConfirm]=useState(false);
 return <section className="card"><h2>Registrar observación sin pase vinculado</h2>
 {state.status==="saved"?<div role="status"><p>Observación registrada sin pase vinculado. Recibo: <strong>{state.receipt}</strong></p><a className="guard-link" href={"/guard/goods?"+new URLSearchParams({shift})}>Registrar otro movimiento</a></div>:<form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={requestKey}/>
 <label>Código de referencia<input name="code" value={code} onChange={e=>setCode(e.target.value)} required maxLength={32} autoComplete="off" disabled={pending}/></label>
 <label>Dirección<select name="direction" value={direction} onChange={e=>setDirection(e.target.value as GoodsDirection)} disabled={pending}>{movementDirections.map(v=><option key={v} value={v}>{movementDirectionLabels[v]}</option>)}</select></label>
 <label>Cantidad observada (según unidad de catálogo)<input name="quantity" value={quantity} onChange={e=>setQuantity(e.target.value)} inputMode="numeric" pattern="[1-9][0-9]{0,5}" required maxLength={6} disabled={pending}/></label>
 <label>Tipo de documento presentado<select name="document_kind" value={kind} onChange={e=>{setKind(e.target.value as GoodsDocumentKind);if(e.target.value==="none")setRef("");}} disabled={pending}>{movementDocumentKinds.map(v=><option key={v} value={v}>{movementDocumentLabels[v]}</option>)}</select></label>
 {kind!=="none"?<label>Folio de referencia<input name="document_ref" value={ref} onChange={e=>setRef(e.target.value)} required maxLength={32} autoComplete="off" disabled={pending}/></label>:<input type="hidden" name="document_ref" value=""/>}
 <p className="muted">Usa sólo el folio interno del documento, no datos personales, números de identificación ni fotografías. El registro no valida el documento.</p>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" checked={confirm} onChange={e=>setConfirm(e.target.checked)} required disabled={pending}/>Confirmo que observé este movimiento conforme al procedimiento del puesto; no estoy otorgando autorización y este registro no se vinculará a un pase.</label>
 <button disabled={pending}>{pending?"Registrando…":"Registrar observación"}</button>
 </form>}
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 </section>;
}
