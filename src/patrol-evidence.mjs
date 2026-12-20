import {isUuid} from "./identity.mjs";
export const MAX_EVIDENCE_INPUT=1200000,MAX_EVIDENCE_BYTES=64000,MAX_PATROL_PDF_BYTES=4000000,MAX_MASKS=30;
export const sha256Pattern=/^[a-f0-9]{64}$/;
export const validEvidenceKey=key=>typeof key==="string"&&sha256Pattern.test(key);
export function validMask(mask){return Boolean(mask&&[mask.x,mask.y,mask.w,mask.h].every(Number.isFinite)&&mask.x>=0&&mask.y>=0&&mask.w>0&&mask.h>0&&mask.x+mask.w<=1.000001&&mask.y+mask.h<=1.000001);}
export function rectFromDrag(a,b){
 const clamp=n=>Math.max(0,Math.min(1,n));
 if(!a||!b||![a.x,a.y,b.x,b.y].every(Number.isFinite))return null;
 const x=clamp(Math.min(a.x,b.x)),y=clamp(Math.min(a.y,b.y)),endX=clamp(Math.max(a.x,b.x)),endY=clamp(Math.max(a.y,b.y));
 return endX-x>=.01&&endY-y>=.01?{x,y,w:endX-x,h:endY-y}:null;
}
export function paintMaskedImage(canvas,source,masks){
 if(!Array.isArray(masks)||masks.length>MAX_MASKS||!masks.every(validMask)||!source.width||!source.height)throw Error("Invalid mask");
 canvas.width=source.width;canvas.height=source.height;
 const ctx=canvas.getContext("2d");if(!ctx)throw Error("Canvas unavailable");
 ctx.fillStyle="#fff";ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(source,0,0);
 ctx.fillStyle="#000";
 for(const m of masks){
  // Expand edges to whole pixels: no partially covered pixel or removable annotation.
  const x=Math.floor(m.x*canvas.width),y=Math.floor(m.y*canvas.height),right=Math.ceil((m.x+m.w)*canvas.width),bottom=Math.ceil((m.y+m.h)*canvas.height);
  ctx.fillRect(x,y,right-x,bottom-y);
 }
 return canvas;
}
export function validReportMeta(value,runId){
 return Boolean(value&&isUuid(runId)&&value.run_id===runId&&typeof value.sha256==="string"&&sha256Pattern.test(value.sha256)&&Number.isInteger(value.size_bytes)&&value.size_bytes>=100&&value.size_bytes<=MAX_PATROL_PDF_BYTES&&Number.isInteger(value.image_count)&&value.image_count>=0&&value.image_count<=50&&typeof value.generated_at==="string"&&Number.isFinite(Date.parse(value.generated_at)));
}
