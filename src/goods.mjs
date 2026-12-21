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
