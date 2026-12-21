"use client";
import {useActionState,useState} from "react";
import {movementDirectionLabels,movementDocumentLabels} from "../../../goods.mjs";
import type {GoodsAuthorizationPreview} from "../../../goods.mjs";
import {validateAuthorization,recordAuthorized,type GoodsValidationState,type GoodsMovementState} from "./actions";
const initial:GoodsValidationState={status:"idle"};
const initialRecord:GoodsMovementState={status:"idle"};
const units={piece:"pieza(s)",box:"caja(s)",pallet:"tarima(s)"};
const messages:Record<string,string>={invalid:"Revisa el identificador y la confirmación.",forbidden:"Turno o permisos no disponibles.",unavailable:"El pase no está disponible para este puesto o dejó de estar vigente.",conflict:"La solicitud ya corresponde a otro registro.",failed:"No se confirmó la operación. Consulta los recibos y reintenta sin recargar."};
function Confirm({organization,shift,preview,request}:{organization:string;shift:string;preview:GoodsAuthorizationPreview;request:string}){
 const [state,action,pending]=useActionState(recordAuthorized,initialRecord);
 return <article className="shift-card"><h3>Última consulta del pase</h3>
 <p>{preview.item_code} · {preview.item_label} · {movementDirectionLabels[preview.direction]} · {preview.quantity} {units[preview.unit]}</p>
 <p>{movementDocumentLabels[preview.document_kind]} · {preview.document_ref}</p>
 <p>Vence: {new Date(preview.expires_at).toISOString().replace("T"," ").slice(0,19)} UTC. Se revalidará al confirmar.</p>
 {state.status==="saved"?<p role="status">Observación vinculada al pase. Recibo: <strong>{state.receipt}</strong></p>:<form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={request}/><input type="hidden" name="authorization" value={preview.authorization_id}/>
 <input type="hidden" name="code" value={preview.item_code}/><input type="hidden" name="direction" value={preview.direction}/><input type="hidden" name="quantity" value={preview.quantity}/><input type="hidden" name="document_kind" value={preview.document_kind}/><input type="hidden" name="document_ref" value={preview.document_ref}/>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" required/>Comprobé físicamente bien, cantidad, dirección y documento según el procedimiento del puesto y observé el movimiento. No concedo autorización física automática.</label>
 <button disabled={pending}>{pending?"Registrando…":"Registrar con pase"}</button></form>}
 {!pending&&messages[state.status]&&<p role="status">{messages[state.status]}</p>}
 </article>;
}
export function GoodsAuthorizationForm({organization,shift}:{organization:string;shift:string}){
 const [state,action,pending]=useActionState(validateAuthorization,initial),[id,setId]=useState("");
 return <section className="card"><h2>Consultar pase administrativo</h2><form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/>
 <label>Identificador del pase<input name="authorization" value={id} onChange={e=>setId(e.target.value)} required maxLength={36} autoComplete="off" spellCheck={false}/></label>
 <button disabled={pending}>{pending?"Verificando…":"Consultar pase"}</button></form>
 {!pending&&messages[state.status]&&<p role="status">{messages[state.status]}</p>}
 {!pending&&state.status==="available"&&state.preview&&state.request&&state.preview.authorization_id===id.toLowerCase()&&<Confirm key={state.request} organization={organization} shift={shift} preview={state.preview} request={state.request}/>}
 </section>;
}
