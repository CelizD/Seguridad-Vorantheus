export const VISITOR_NAME_LIMIT=120;
export const VISITOR_PURPOSES=Object.freeze({meeting:"Reunión",delivery:"Entrega",service:"Servicio",other:"Otro"});
export function validVisitor(name,purpose){
 return typeof name==="string"&&Array.from(name.trim()).length>=1&&Array.from(name.trim()).length<=VISITOR_NAME_LIMIT&&typeof purpose==="string"&&Object.hasOwn(VISITOR_PURPOSES,purpose);
}
export function visitorState(state){return state==="open"||state==="closed"?state:"all";}
