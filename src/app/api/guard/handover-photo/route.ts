import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,evidenceKey,privateHeaders,readBoundedBytes,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {MAX_EVIDENCE_INPUT,MAX_EVIDENCE_BYTES,MAX_MASKS,sha256Pattern} from "../../../../patrol-evidence.mjs";
import {normalizePatrolEvidence,digestBytes,signEvidence} from "../../../../patrol-report.mjs";
export const runtime="nodejs";
const uuid=(v:string)=>isUuid(v)&&v===v.toLowerCase();
const validSide=(v:string)=>v==="outgoing"||v==="incoming";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")!=="image/jpeg")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",handover=p.get("handover")??"",side=p.get("side")??"",id=p.get("request")??"",redactions=Number(p.get("redactions"));
 if(!uuid(handover)||!uuid(id)||!validSide(side)||!p.has("redactions")||!Number.isInteger(redactions)||redactions<0||redactions>MAX_MASKS)return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 let jpeg:Buffer;try{jpeg=await normalizePatrolEvidence(await readBoundedBytes(request,MAX_EVIDENCE_INPUT));}catch{return evidenceError(400,"image");}
 const sha=digestBytes(jpeg),signature=signEvidence(key,["handover-photo",ctx.actor,org,handover,side,id,redactions,sha].join("|"));
 const {data,error}=await ctx.supabase.rpc("save_handover_photo",{p_org:org,p_handover:handover,p_side:side,p_request:id,p_jpeg_b64:jpeg.toString("base64"),p_redactions:redactions,p_signature:signature});
 if(error)return rpcEvidenceError(error);
 if(!data||data.handover_id!==handover||data.side!==side||data.request_id!==id||data.sha256!==sha||!Number.isFinite(Date.parse(data.uploaded_at)))return evidenceError(503,"receipt");
 return Response.json({ok:true,receipt:{...data,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
}
export async function GET(request:NextRequest){
 if(request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",handover=p.get("handover")??"",side=p.get("side")??"",own=p.get("own");
 if(!uuid(handover)||!validSide(side)||(own!=="true"&&own!=="false"))return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const signature=signEvidence(key,["handover-read",ctx.actor,org,handover,side,own].join("|"));
 const {data,error}=await ctx.supabase.rpc("get_handover_photo_file",{p_org:org,p_handover:handover,p_side:side,p_own:own==="true",p_signature:signature});
 if(error)return rpcEvidenceError(error);if(!data)return evidenceError(404,"missing");
 if(typeof data.jpeg_b64!=="string"||data.jpeg_b64.length>88000||!sha256Pattern.test(data.sha256))return evidenceError(503,"file");
 const jpeg=Buffer.from(data.jpeg_b64,"base64");
 if(jpeg.length<100||jpeg.length>MAX_EVIDENCE_BYTES||jpeg.length!==data.size_bytes||jpeg[0]!==255||jpeg[1]!==216||jpeg.at(-2)!==255||jpeg.at(-1)!==217||digestBytes(jpeg)!==data.sha256)return evidenceError(503,"file");
 return new Response(new Uint8Array(jpeg),{headers:{...privateHeaders,"Content-Type":"image/jpeg","Content-Disposition":'attachment; filename="relevo-foto.jpg"'}});
}
