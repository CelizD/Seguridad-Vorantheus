export const INCIDENT_CATEGORIES=Object.freeze({access:"Acceso",property:"Bienes",safety:"Seguridad",other:"Otro"});
export const INCIDENT_SEVERITIES=Object.freeze({low:"Baja",medium:"Media",high:"Alta"});
export const INCIDENT_STATES=Object.freeze({open:"Abierto",in_review:"En revisión",resolved:"Resuelto"});
export const TITLE_LIMIT=120,DESCRIPTION_LIMIT=2000,NOTE_LIMIT=1000;
const bounded=(value,max)=>typeof value==="string"&&Array.from(value.trim()).length>=1&&Array.from(value.trim()).length<=max;
export function validIncident(category,severity,title,description){
 return typeof category==="string"&&Object.hasOwn(INCIDENT_CATEGORIES,category)&&typeof severity==="string"&&Object.hasOwn(INCIDENT_SEVERITIES,severity)&&bounded(title,TITLE_LIMIT)&&bounded(description,DESCRIPTION_LIMIT);
}
export function validIncidentTransition(expected,next,note){
 return ((expected==="open"&&next==="in_review")||(expected==="in_review"&&next==="resolved"))&&bounded(note,NOTE_LIMIT);
}
export function incidentState(value){return value==="open"||value==="in_review"||value==="resolved"?value:"all";}
