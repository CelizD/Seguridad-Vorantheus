import {isUuid} from "./identity.mjs";
export const INSTRUCTION_PAGE_SIZE=20,MAX_INSTRUCTION_TITLE=120,MAX_INSTRUCTION_BODY=4000;
export const canManageInstructions=role=>role==="owner"||role==="admin";
export const canSuperviseInstructions=role=>canManageInstructions(role)||role==="supervisor";
export const canReadInstructions=role=>role==="guard"||role==="supervisor";
export const instructionPriority=value=>value==="normal"||value==="urgent";
export const instructionState=value=>["all","active","archived"].includes(value);
export function validInstructionContent(title,body,priority){
 return typeof title==="string"&&Array.from(title.trim()).length>=1&&Array.from(title.trim()).length<=MAX_INSTRUCTION_TITLE&&typeof body==="string"&&Array.from(body.trim()).length>=1&&Array.from(body.trim()).length<=MAX_INSTRUCTION_BODY&&instructionPriority(priority);
}
export function instructionPage(value){
 const n=typeof value==="string"&&/^\d{1,4}$/.test(value)?Number(value):1;
 return Math.min(5001,Math.max(1,n));
}
export function matchesInstructionReceipt(request,receipt){
 if(!request||!receipt||![request.organizationId,request.userId,request.instructionId,request.revisionId].every(v=>isUuid(v)&&v===v.toLowerCase()))return false;
 return receipt.organization_id===request.organizationId&&receipt.user_id===request.userId&&receipt.instruction_id===request.instructionId&&receipt.revision_id===request.revisionId&&typeof receipt.acknowledged_at==="string"&&Number.isFinite(Date.parse(receipt.acknowledged_at));
}
export function validInstructionRequest(request){
 return Boolean(request&&typeof request==="object"&&!Array.isArray(request)&&Object.keys(request).length===4&&["organizationId","userId","instructionId","revisionId"].every(k=>isUuid(request[k])&&request[k]===request[k].toLowerCase()));
}
