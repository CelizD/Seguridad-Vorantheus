import {MAX_PATROL_PDF_BYTES,sha256Pattern} from "./patrol-evidence.mjs";
export function validMasterMeta(value,id){
 return Boolean(value&&typeof value==='object'&&value.handover_id===id&&typeof value.sha256==='string'&&sha256Pattern.test(value.sha256)&&Number.isInteger(value.size_bytes)&&value.size_bytes>=100&&value.size_bytes<=MAX_PATROL_PDF_BYTES&&typeof value.generated_at==="string"&&Number.isFinite(Date.parse(value.generated_at)));
}
