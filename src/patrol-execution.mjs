import {isUuid} from "./identity.mjs";
import {validDate,validGpsSample,shiftRange} from "./attendance.mjs";
import {validIsoTime,canUseGuardWorkspace} from "./guard-queue.mjs";
import {parsePointQr,MAX_PATROL_STEPS} from "./patrol.mjs";
export const PATROL_STATES=Object.freeze({in_progress:"En recorrido",completed:"Completado",incomplete:"Incompleto"});
export const PATROL_LOCATION=Object.freeze({inside:"Dentro del radio",outside:"Fuera del radio",uncertain:"GPS impreciso",missing:"Sin ubicación",not_configured:"Sin referencia GPS"});
const uuid=value=>isUuid(value)&&value===value.toLowerCase();
const exact=(value,keys)=>Boolean(value&&typeof value==="object"&&!Array.isArray(value)&&Object.keys(value).length===keys.length&&keys.every(k=>Object.hasOwn(value,k)));
const step=value=>Number.isInteger(value)&&value>=1&&value<=MAX_PATROL_STEPS;
export const canExecutePatrol=canUseGuardWorkspace;
export function validPatrolOperation(op){
 if(!op||!uuid(op.id)||!uuid(op.userId)||!uuid(op.organizationId))return false;
 const common=["id","userId","organizationId","kind"];
 if(op.kind==="start")return exact(op,[...common,"shiftId","routeId","revisionId"])&&uuid(op.shiftId)&&uuid(op.routeId)&&uuid(op.revisionId);
 if(op.kind==="visit")return exact(op,[...common,"runId","position","qr","sample"])&&uuid(op.runId)&&step(op.position)&&parsePointQr(op.qr)!==null&&
 (op.sample===null||(exact(op.sample,["latitude","longitude","accuracy"])&&validGpsSample(op.sample)));
 if(op.kind==="finish")return exact(op,[...common,"runId","complete"])&&uuid(op.runId)&&typeof op.complete==="boolean";
 return false;
}
export function matchesPatrolReceipt(op,r){
 if(!validPatrolOperation(op)||!r||r.id!==op.id||r.userId!==op.userId||r.organizationId!==op.organizationId||r.kind!==op.kind)return false;
 if(op.kind==="start")return r.runId===op.id&&r.status==="in_progress";
 if(r.runId!==op.runId)return false;
 if(op.kind==="visit")return uuid(r.visitId)&&r.position===op.position&&validIsoTime(r.recordedAt)&&Object.hasOwn(PATROL_LOCATION,r.locationStatus);
 return r.status===(op.complete?"completed":"incomplete");
}
export const needsPatrolReview=status=>status!=="inside";
export function nextPatrolStep(steps){return steps.find(s=>s.visit_id===null)??null;}
export function patrolDateRange(query={},now=new Date()){
 const initial=shiftRange(now),end=new Date(Date.parse(initial.to)-14*86400000).toISOString().slice(0,10);
 if(query.from===undefined&&query.to===undefined)return {from:initial.from,to:end,invalid:false};
 return validDate(query.from)&&validDate(query.to)&&query.from<=query.to&&Date.parse(query.to)-Date.parse(query.from)<=31*86400000
 ?{from:query.from,to:query.to,invalid:false}:{from:initial.from,to:end,invalid:true};
}
