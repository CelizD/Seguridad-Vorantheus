// Shared simulation UI validation; PostgreSQL independently enforces the contract.
export const DRILL_STATUSES=Object.freeze({all:"Todos",pending:"Pendiente de reconocimiento",acknowledged:"Reconocido",closed:"Cerrado"});
export const DRILL_OUTCOMES=Object.freeze({completed:"Ejercicio completado",needs_review:"Requiere revisión"});
export const canHandlePanicDrill=role=>["owner","admin","supervisor","monitor"].includes(role);
export const validDrillStatus=value=>typeof value==="string"&&Object.hasOwn(DRILL_STATUSES,value);
export function validDrillTransition(expected,next,outcome){
 return (expected==="pending"&&next==="acknowledged"&&outcome==="")||(expected==="acknowledged"&&next==="closed"&&typeof outcome==="string"&&Object.hasOwn(DRILL_OUTCOMES,outcome));
}

export const DRILL_TARGETS=Object.freeze({supervisor:"Supervisión asignada",administration:"Administración de la empresa"});
export const DRILL_REASONS=Object.freeze({coordination:"Coordinación",procedure_review:"Revisión del procedimiento",training_gap:"Necesidad de capacitación"});
export const DRILL_REVIEWS=Object.freeze({verified:"Revisión realizada",requires_followup:"Requiere seguimiento"});
export function validDrillFollowup(stage,target,detail){
 return typeof target==="string"&&Object.hasOwn(DRILL_TARGETS,target)&&typeof detail==="string"&&((stage==="requested"&&Object.hasOwn(DRILL_REASONS,detail))||(stage==="reviewed"&&Object.hasOwn(DRILL_REVIEWS,detail)));
}
