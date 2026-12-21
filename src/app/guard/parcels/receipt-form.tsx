"use client";
import {useActionState,useState} from "react";
import {parcelKinds,parcelConditions,parcelDocumentKinds,parcelKindLabels,parcelConditionLabels,parcelDocumentLabels} from "../../../parcels.mjs";
import type {ParcelKind,ParcelCondition,ParcelDocumentKind} from "../../../parcels.mjs";
import {recordReceipt,type ReceiptState} from "./actions";
const initial:ReceiptState={status:"idle"};
const messages:Record<string,string>={invalid:"Revisa los datos y la confirmación.",forbidden:"El turno o los permisos no están disponibles.",unavailable:"El turno o punto de recepción no está habilitado.",conflict:"La solicitud ya se registró con otros datos. Consulta los registros recientes.",failed:"No se confirmó el registro. Reintenta sin cambiar los datos ni recargar la página."};
export function ParcelReceiptForm({organization,shift,request,enabled}:{organization:string;shift:string;request:string;enabled:boolean}){
 const [state,action,pending]=useActionState(recordReceipt,initial);
 const [requestKey]=useState(request),[kind,setKind]=useState<ParcelKind>("box"),[condition,setCondition]=useState<ParcelCondition>("unknown"),[destination,setDestination]=useState(""),[doc,setDoc]=useState<ParcelDocumentKind>("none"),[ref,setRef]=useState(""),[confirm,setConfirm]=useState(false);
 const [wasEnabled]=useState(enabled);
 if(!wasEnabled&&!enabled)return <section className="card"><h2>Recepción no habilitada</h2><p className="notice">Este puesto no tiene un punto de recepción activo. Consulta a tu supervisor.</p></section>;
 return <section className="card"><h2>Registrar recepción de un paquete</h2>
 {state.status==="saved"?<div role="status"><p>Recepción registrada. Recibo interno: <strong>{state.receipt}</strong></p><a className="guard-link" href={"/guard/parcels?"+new URLSearchParams({shift})}>Consultar o registrar otro paquete</a></div>:<>
 {!enabled&&<p className="notice">Este puesto no tiene un punto de recepción activo. No se permiten registros nuevos; puedes reintentar una solicitud previamente enviada sin cambiar datos.</p>}
 <form action={action} className="form">
 <input type="hidden" name="organization" value={organization}/><input type="hidden" name="shift" value={shift}/><input type="hidden" name="request" value={requestKey}/>
 <label>Tipo de paquete<select name="kind" value={kind} onChange={e=>setKind(e.target.value as ParcelKind)} disabled={pending}>{parcelKinds.map(v=><option key={v} value={v}>{parcelKindLabels[v]}</option>)}</select></label>
 <label>Condición externa observada<select name="condition" value={condition} onChange={e=>setCondition(e.target.value as ParcelCondition)} disabled={pending}>{parcelConditions.map(v=><option key={v} value={v}>{parcelConditionLabels[v]}</option>)}</select></label>
 <label>Código interno del área de destino<input name="destination" value={destination} onChange={e=>setDestination(e.target.value)} required maxLength={32} autoComplete="off" placeholder="AREA-01" disabled={pending}/></label>
 <label>Documento presentado<select name="document_kind" value={doc} onChange={e=>{setDoc(e.target.value as ParcelDocumentKind);if(e.target.value==="none")setRef("");}} disabled={pending}>{parcelDocumentKinds.map(v=><option key={v} value={v}>{parcelDocumentLabels[v]}</option>)}</select></label>
 {doc!=="none"?<label>Folio interno de referencia<input name="document_ref" value={ref} onChange={e=>setRef(e.target.value)} required maxLength={32} autoComplete="off" disabled={pending}/></label>:<input type="hidden" name="document_ref" value=""/>}
 <p className="muted">Usa códigos internos no personales. No introduzcas nombres, teléfonos, domicilios, número de rastreo externo, fotografías ni documentos completos. No se verifica el contenido del paquete.</p>
 <label className="check-label"><input type="checkbox" name="confirm" value="yes" checked={confirm} onChange={e=>setConfirm(e.target.checked)} required disabled={pending}/>Confirmo haber observado la recepción de este paquete en mi puesto. No confirmo una entrega al destinatario.</label>
 <button disabled={pending}>{pending?"Registrando…":enabled?"Registrar recepción":"Reintentar solicitud"}</button>
 </form></>}
 {!pending&&messages[state.status]&&<p role="status" className="notice">{messages[state.status]}</p>}
 </section>;
}
