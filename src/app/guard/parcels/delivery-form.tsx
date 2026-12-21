"use client";
import {useActionState,useState} from "react";
import {parcelKindLabels,parcelConditionLabels} from "../../../parcels.mjs";
import type {ParcelDeliveryPreview} from "../../../parcels.mjs";
import {validateDelivery,recordDelivery,type DeliveryPreviewState,type ReceiptState} from "./actions";
const initialPreview:DeliveryPreviewState={status:"idle"},initialReceipt:ReceiptState={status:"idle"};
const messages:Record<string,string>={invalid:"Revisa el identificador y la confirmación.",forbidden:"El turno o los permisos no están disponibles.",unavailable:"El permiso no está disponible para este puesto o ya no está vigente.",conflict:"La solicitud se registró con otros datos. Consulta con tu supervisor.",failed:"No se confirmó la operación. Reintenta sin cambiar los datos ni recargar."};
function ConfirmDelivery({organization,shift,preview,request}:{organization:string;shift:string;preview:ParcelDeliveryPreview;request:string}){
 const [state,action,pending]=useActionState(recordDelivery,initialReceipt),[confirmed,setConfirmed]=useState(false);
 return <div className="card"><h3>Permiso localizado</h3><p>{parcelKindLabels[preview.parcel_kind]} · {parcelConditionLabels[preview.observed_condition]} · Destino interno {preview.destination_code}</p><p>Recibo: <code>{preview.receipt_id}</code></p><p>Vigencia: {new Date(preview.expires_at).toISOString().slice(0,19).replace("T"," ")} UTC</p>
 {state.status==="saved"?<p role="status">Entrega observada registrada. Recibo de entrega: <strong>{state.receipt}</strong></p>:<form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="authorization" value={preview.authorization_id}/><input type="hidden" name="request" value={request}/>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" checked={confirmed} onChange={e=>setConfirmed(e.target.checked)} required disabled={pending}/>Confirmo que verifiqué al destinatario y observé la entrega de este paquete según el procedimiento del puesto. No estoy registrando sus datos personales.</label>
 <button disabled={pending}>{pending?"Registrando…":"Registrar entrega"}</button></form>}
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 </div>;
}
export function ParcelDeliveryForm({organization,shift}:{organization:string;shift:string}){
 const [state,action,pending]=useActionState(validateDelivery,initialPreview),[authorization,setAuthorization]=useState("");
 return <section className="card"><h2>Entrega autorizada</h2><p className="muted">El propietario o administrador emite un permiso de un uso. Verifica el paquete y destinatario por el procedimiento humano antes de entregar.</p>
 <form action={action} className="form"><input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><label>Identificador de permiso<input name="authorization" value={authorization} onChange={e=>setAuthorization(e.target.value)} maxLength={36} required autoComplete="off" disabled={pending}/></label><button disabled={pending}>{pending?"Validando…":"Consultar permiso"}</button></form>
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 {state.status==="available"&&state.preview&&state.request&&<ConfirmDelivery key={state.preview.authorization_id+":"+state.request} organization={organization} shift={shift} preview={state.preview} request={state.request}/>}
 </section>;
}
