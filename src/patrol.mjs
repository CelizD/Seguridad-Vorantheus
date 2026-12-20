import {isUuid} from "./identity.mjs";
export const MAX_PATROL_STEPS=50,MAX_PRINT_LABELS=100;
export const canManagePatrols=role=>["owner","admin"].includes(role);
export const canViewPatrols=role=>canManagePatrols(role)||role==="supervisor";
export const normalizePointCode=value=>typeof value==="string"&&/^[A-Z0-9-]{1,32}$/.test(value.trim().toUpperCase())?value.trim().toUpperCase():null;
export const validPatrolName=value=>typeof value==="string"&&value.trim().length>=1&&value.trim().length<=100;
export const validPointInstructions=value=>typeof value==="string"&&value.trim().length<=240;
export function validPointLocation(lat,lon,radius){
 return (lat===null&&lon===null&&radius===null)||(typeof lat==="number"&&Number.isFinite(lat)&&lat>=-90&&lat<=90&&typeof lon==="number"&&Number.isFinite(lon)&&lon>=-180&&lon<=180&&Number.isInteger(radius)&&radius>=10&&radius<=500);
}
export function validOrderedPoints(points,max=MAX_PATROL_STEPS){
 return Array.isArray(points)&&points.length>=1&&points.length<=max&&points.every(id=>isUuid(id)&&id===id.toLowerCase())&&new Set(points).size===points.length;
}
export function pointQrPayload(code){
 if(!isUuid(code))throw Error("Invalid point code");
 return "SV-POINT:v1:"+code.toLowerCase();
}
export function parsePointQr(payload){
 if(typeof payload!=="string"||payload.length>80)return null;
 const match=/^SV-POINT:v1:([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/.exec(payload.trim());
 return match?.[1]??null;
}
export function movePoint(points,index,direction){
 if(!Array.isArray(points)||!Number.isInteger(index)||![1,-1].includes(direction)||index<0||index>=points.length||index+direction<0||index+direction>=points.length)return points;
 const next=[...points];[next[index],next[index+direction]]=[next[index+direction],next[index]];return next;
}
