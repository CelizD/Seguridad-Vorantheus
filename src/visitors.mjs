export const VISITOR_NAME_LIMIT=120;
export const VISITOR_PURPOSES=Object.freeze({meeting:"Reunión",delivery:"Entrega",service:"Servicio",other:"Otro"});
export function validVisitor(name,purpose){
 return typeof name==="string"&&Array.from(name.trim()).length>=1&&Array.from(name.trim()).length<=VISITOR_NAME_LIMIT&&typeof purpose==="string"&&Object.hasOwn(VISITOR_PURPOSES,purpose);
}
export function visitorState(state){return state==="open"||state==="closed"?state:"all";}

export const PREREGISTRATION_STATES=Object.freeze(["all","planned","active","expired","cancelled","arrived"]);
export function validPreregistrationName(name,purpose){
 return validVisitor(name,purpose)&&!/[\u0000-\u001f\u007f-\u009f]/u.test(name);
}
export function preregistrationState(state){return PREREGISTRATION_STATES.includes(state)?state:"all";}
