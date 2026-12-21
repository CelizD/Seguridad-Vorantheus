// Shared simulation UI validation; PostgreSQL independently enforces the contract.
export const DRILL_STATUSES=Object.freeze({all:"Todos",pending:"Pendiente de reconocimiento",acknowledged:"Reconocido",closed:"Cerrado"});
export const DRILL_OUTCOMES=Object.freeze({completed:"Ejercicio completado",needs_review:"Requiere revisión"});
export const canHandlePanicDrill=role=>["owner","admin","supervisor","monitor"].includes(role);
export const validDrillStatus=value=>typeof value==="string"&&Object.hasOwn(DRILL_STATUSES,value);
export function validDrillTransition(expected,next,outcome){
 return (expected==="pending"&&next==="acknowledged"&&outcome==="")||(expected==="acknowledged"&&next==="closed"&&typeof outcome==="string"&&Object.hasOwn(DRILL_OUTCOMES,outcome));
}
