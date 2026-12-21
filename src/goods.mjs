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
