import {isUuid} from "./identity.mjs";
export const canReadGoodsCatalog=role=>["owner","admin","supervisor"].includes(role);
export const canManageGoodsCatalog=role=>role==="owner"||role==="admin";
export const goodsKinds=Object.freeze(["asset","merchandise"]);
export const goodsUnits=Object.freeze(["piece","box","pallet"]);
export const goodsStates=Object.freeze(["all","active","retired"]);
export const validGoodsCode=x=>typeof x==="string"&&/^[A-Z0-9][A-Z0-9-]{0,31}$/.test(x);
const trimSpaces=x=>x.replace(/^ +| +$/g,"");
const labelOk=x=>typeof x==="string"&&x.length>=1&&x.length<=80&&x===trimSpaces(x)&&/^[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ .,_()/+\-]+$/.test(x)&&/[A-Za-z0-9ÁÉÍÓÚÜÑáéíóúüñ]/.test(x);
const kindUnit=(kind,unit)=>goodsKinds.includes(kind)&&goodsUnits.includes(unit)&&(kind!=="asset"||unit==="piece");
export function normalizeGoodsItem(code,label,kind,unit){
 if(typeof code!=="string"||code.length>64||typeof label!=="string"||label.length>100)return null;
 code=trimSpaces(code);label=trimSpaces(label);
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(code)||!labelOk(label)||!kindUnit(kind,unit))return null;
 return {code:code.toUpperCase(),label,kind,unit};
}
export function validGoodsItem(x){
 const keys=["item_id","item_code","item_label","item_kind","unit","created_at","retired_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 if(!isUuid(x.item_id)||!validGoodsCode(x.item_code)||!labelOk(x.item_label)||!kindUnit(x.item_kind,x.unit)||typeof x.created_at!=="string"||!Number.isFinite(Date.parse(x.created_at)))return false;
 return x.retired_at===null||(typeof x.retired_at==="string"&&Number.isFinite(Date.parse(x.retired_at))&&Date.parse(x.retired_at)>=Date.parse(x.created_at));
}

export const movementDirections=Object.freeze(["entry","exit"]);
export const movementDocumentKinds=Object.freeze(["none","delivery_note","dispatch_note","internal_pass"]);
export const movementDirectionLabels=Object.freeze({entry:"Entrada",exit:"Salida"});
export const movementDocumentLabels=Object.freeze({none:"Sin documento presentado",delivery_note:"Remisión",dispatch_note:"Nota de salida",internal_pass:"Pase interno"});
export function normalizeGoodsMovement(code,direction,quantity,documentKind,documentRef){
 if(typeof code!=="string"||code.length>64||typeof quantity!=="string"||!/^([1-9][0-9]{0,5})$/.test(quantity)||Number(quantity)>100000||!movementDirections.includes(direction)||!movementDocumentKinds.includes(documentKind)||typeof documentRef!=="string"||documentRef.length>64)return null;
 const c=trimSpaces(code),ref=trimSpaces(documentRef);
 if(!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(c)|| (documentKind==="none"?documentRef!=="":!/^[A-Za-z0-9][A-Za-z0-9-]{0,31}$/.test(ref)))return null;
 return {code:c.toUpperCase(),direction,quantity:Number(quantity),documentKind,documentRef:documentKind==="none"?null:ref.toUpperCase()};
}
export function validGoodsMovement(x){
 const keys=["movement_id","item_code","item_label","item_kind","unit","direction","quantity","document_kind","document_ref","recorded_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 return isUuid(x.movement_id)&&validGoodsCode(x.item_code)&&labelOk(x.item_label)&&kindUnit(x.item_kind,x.unit)&&movementDirections.includes(x.direction)&&Number.isInteger(x.quantity)&&x.quantity>=1&&x.quantity<=100000&&movementDocumentKinds.includes(x.document_kind)&& (x.document_kind==="none"?x.document_ref===null:validGoodsCode(x.document_ref))&&typeof x.recorded_at==="string"&&Number.isFinite(Date.parse(x.recorded_at));
}

export function normalizeGoodsAuthorization(code,direction,quantity,kind,ref,minutes){
 const v=normalizeGoodsMovement(code,direction,quantity,kind,ref);
 if(!v||v.documentKind==="none"||typeof minutes!=="string"||!/^[1-9][0-9]{1,2}$/.test(minutes)||Number(minutes)<15||Number(minutes)>480)return null;
 return {...v,documentKind:v.documentKind,documentRef:v.documentRef,minutes:Number(minutes)};
}
const previewKeys=["authorization_id","item_code","item_label","item_kind","unit","direction","quantity","document_kind","document_ref","expires_at"];
export function validGoodsAuthorizationPreview(x){
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==previewKeys.length||!previewKeys.every(k=>Object.hasOwn(x,k)))return false;
 const {authorization_id,expires_at,...row}=x;
 return isUuid(authorization_id)&&row.document_kind!=="none"&&validGoodsMovement({...row,movement_id:authorization_id,recorded_at:expires_at});
}
export function validGoodsAuthorization(x){
 if(!x||typeof x!=="object"||Array.isArray(x))return false;
 const {post_name,created_at,state,movement_id,...preview}=x;
 return validGoodsAuthorizationPreview(preview)&&typeof post_name==="string"&&post_name.length>0&&typeof created_at==="string"&&Number.isFinite(Date.parse(created_at))&&Date.parse(x.expires_at)>Date.parse(created_at)&&["available","expired","revoked","consumed","unavailable"].includes(state)&&(state==="consumed"?isUuid(movement_id):movement_id===null);
}
export function validGoodsMovementAccess(x){
 if(!x||typeof x!=="object"||Array.isArray(x)||!Object.hasOwn(x,"authorization_id"))return false;
 const {authorization_id,...row}=x;
 return validGoodsMovement(row)&&(authorization_id===null||(isUuid(authorization_id)&&row.document_kind!=="none"));
}

export const goodsReportKeys=Object.freeze(["available","consumed","entry_linked","entry_unlinked","exit_linked","exit_unlinked","expired","revoked","unavailable"]);
export const validGoodsReportDays=x=>x==="7"||x==="30";
export function validGoodsHistory(x){
 if(!x||typeof x!=="object"||Array.isArray(x))return false;
 const {linked,...row}=x;
 return typeof linked==="boolean"&&validGoodsMovement({...row,document_kind:"none",document_ref:null})&&Object.keys(row).length===8&&!Object.hasOwn(row,"document_kind")&&!Object.hasOwn(row,"document_ref");
}
export function validGoodsReport(x,org,site,days){
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==9||!isUuid(org)||!isUuid(site)||x.organization_id!==org||x.site_id!==site||x.format!=="vorantheus-goods-report-v1"||x.privacy_threshold!==5||![7,30].includes(days)||x.days!==days||typeof x.as_of!=="string"||!Number.isFinite(Date.parse(x.as_of))||!Array.isArray(x.rows)||x.rows.length!==goodsReportKeys.length)return false;
 const date=new Date(x.as_of);
 if(x.to_day!==date.toISOString().slice(0,10))return false;
 date.setUTCDate(date.getUTCDate()-days+1);
 if(x.from_day!==date.toISOString().slice(0,10))return false;
 return x.rows.every((r,i)=>r&&typeof r==="object"&&!Array.isArray(r)&&Object.keys(r).length===3&&r.key===goodsReportKeys[i]&&((r.status==="suppressed"&&r.count===null)||(r.status==="ok"&&Number.isSafeInteger(r.count)&&(r.count===0||r.count>=5))));
}
