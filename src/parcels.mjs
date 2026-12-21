import {isUuid} from "./identity.mjs";
export const canReadParcelPoints=role=>["owner","admin","supervisor"].includes(role);
export const canManageParcelPoints=role=>role==="owner"||role==="admin";
export const parcelPointStates=Object.freeze(["all","active","retired"]);
export function validParcelPoint(x){
 const keys=["point_id","post_id","post_name","created_at","retired_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 return isUuid(x.point_id)&&isUuid(x.post_id)&&typeof x.post_name==="string"&&x.post_name.length>0&&typeof x.created_at==="string"&&Number.isFinite(Date.parse(x.created_at))&&(x.retired_at===null||(typeof x.retired_at==="string"&&Number.isFinite(Date.parse(x.retired_at))&&Date.parse(x.retired_at)>=Date.parse(x.created_at)));
}

export const parcelKinds=Object.freeze(["envelope","box","bag","other"]);
export const parcelConditions=Object.freeze(["intact","damaged","unknown"]);
export const parcelDocumentKinds=Object.freeze(["none","carrier_label","delivery_note"]);
export const parcelKindLabels=Object.freeze({envelope:"Sobre",box:"Caja",bag:"Bolsa",other:"Otro"});
export const parcelConditionLabels=Object.freeze({intact:"Sin daño visible",damaged:"Daño visible",unknown:"No determinado"});
export const parcelDocumentLabels=Object.freeze({none:"Sin documento presentado",carrier_label:"Etiqueta de transporte",delivery_note:"Comprobante de entrega"});
const internalCode=x=>typeof x==="string"&&/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(x);
const trimSpaces=x=>x.replace(/^ +| +$/g,"");
export function normalizeParcelReceipt(kind,condition,destination,documentKind,documentRef){
 if(!parcelKinds.includes(kind)||!parcelConditions.includes(condition)||!parcelDocumentKinds.includes(documentKind)||typeof destination!=="string"||destination.length>64||typeof documentRef!=="string"||documentRef.length>64)return null;
 const d=trimSpaces(destination),r=trimSpaces(documentRef);
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(d)||(documentKind==="none"?documentRef!=="":!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(r)))return null;
 return {kind,condition,destination:d.toUpperCase(),documentKind,documentRef:documentKind==="none"?null:r.toUpperCase()};
}
export function validParcelReceipt(x){
 const keys=["receipt_id","parcel_kind","observed_condition","destination_code","document_kind","document_ref","recorded_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 return isUuid(x.receipt_id)&&parcelKinds.includes(x.parcel_kind)&&parcelConditions.includes(x.observed_condition)&&internalCode(x.destination_code)&&parcelDocumentKinds.includes(x.document_kind)&&(x.document_kind==="none"?x.document_ref===null:internalCode(x.document_ref))&&typeof x.recorded_at==="string"&&Number.isFinite(Date.parse(x.recorded_at));
}

export const parcelCustodyLabels=Object.freeze({received:"En custodia (recepción observada)",authorized:"Entrega autorizada",expired:"Permiso vencido",delivered:"Entrega registrada"});
const dateOk=x=>typeof x==="string"&&Number.isFinite(Date.parse(x));
const parcelSummary=x=>parcelKinds.includes(x.parcel_kind)&&parcelConditions.includes(x.observed_condition)&&internalCode(x.destination_code);
export function validParcelDeliveryPreview(x){
 const keys=["authorization_id","receipt_id","parcel_kind","observed_condition","destination_code","expires_at"];
 return !!x&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k))&&isUuid(x.authorization_id)&&isUuid(x.receipt_id)&&parcelSummary(x)&&dateOk(x.expires_at);
}
export function validParcelCustody(x){
 const keys=["receipt_id","post_name","parcel_kind","observed_condition","destination_code","recorded_at","state","authorization_id","expires_at","delivery_id","delivered_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k))||!isUuid(x.receipt_id)||typeof x.post_name!=="string"||!x.post_name.length||!parcelSummary(x)||!dateOk(x.recorded_at)||!Object.hasOwn(parcelCustodyLabels,x.state))return false;
 if(x.state==="received")return x.authorization_id===null&&x.expires_at===null&&x.delivery_id===null&&x.delivered_at===null;
 if(!isUuid(x.authorization_id)||!dateOk(x.expires_at)||Date.parse(x.expires_at)<Date.parse(x.recorded_at))return false;
 return x.state==="delivered"?isUuid(x.delivery_id)&&dateOk(x.delivered_at)&&Date.parse(x.delivered_at)>=Date.parse(x.recorded_at)&&Date.parse(x.delivered_at)<=Date.parse(x.expires_at):x.delivery_id===null&&x.delivered_at===null;
}
export function validParcelAuthorizationMinutes(x){return typeof x==="string"&&/^[1-9][0-9]{1,2}$/.test(x)&&Number(x)>=15&&Number(x)<=480;}

export const parcelHistoryLabels=Object.freeze({received:"Recepción",delivered:"Entrega"});
export function validParcelHistory(x){
 const keys=["receipt_id","event_kind","event_at","parcel_kind"];
 return !!x&&typeof x==="object"&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k))&&isUuid(x.receipt_id)&&Object.hasOwn(parcelHistoryLabels,x.event_kind)&&dateOk(x.event_at)&&parcelKinds.includes(x.parcel_kind);
}
export const parcelReportKeys=Object.freeze(["authorization_delivered","authorization_expired","authorization_revoked","authorization_valid","delivered","received"]);
export const validParcelReportDays=x=>x==="7"||x==="30";
export function validParcelReport(x,org,site,days){
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==9||!isUuid(org)||!isUuid(site)||x.organization_id!==org||x.site_id!==site||x.format!=="vorantheus-parcel-report-v1"||x.privacy_threshold!==5||![7,30].includes(days)||x.days!==days||!dateOk(x.as_of)||!Array.isArray(x.rows)||x.rows.length!==parcelReportKeys.length)return false;
 const date=new Date(x.as_of);
 if(x.to_day!==date.toISOString().slice(0,10))return false;
 date.setUTCDate(date.getUTCDate()-days+1);
 if(x.from_day!==date.toISOString().slice(0,10))return false;
 return x.rows.every((r,i)=>r&&typeof r==="object"&&!Array.isArray(r)&&Object.keys(r).length===3&&r.key===parcelReportKeys[i]&&((r.status==="suppressed"&&r.count===null)||(r.status==="ok"&&Number.isSafeInteger(r.count)&&(r.count===0||r.count>=5))));
}
