import {isUuid} from "./identity.mjs";
export const canReadParcelPoints=role=>["owner","admin","supervisor"].includes(role);
export const canManageParcelPoints=role=>role==="owner"||role==="admin";
export const parcelPointStates=Object.freeze(["all","active","retired"]);
export function validParcelPoint(x){
 const keys=["point_id","post_id","post_name","created_at","retired_at"];
 if(!x||typeof x!=="object"||Array.isArray(x)||Object.keys(x).length!==keys.length||!keys.every(k=>Object.hasOwn(x,k)))return false;
 return isUuid(x.point_id)&&isUuid(x.post_id)&&typeof x.post_name==="string"&&x.post_name.length>0&&typeof x.created_at==="string"&&Number.isFinite(Date.parse(x.created_at))&&(x.retired_at===null||(typeof x.retired_at==="string"&&Number.isFinite(Date.parse(x.retired_at))&&Date.parse(x.retired_at)>=Date.parse(x.created_at)));
}
