import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,evidenceKey,privateHeaders,readBoundedBytes,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {MAX_EVIDENCE_INPUT,MAX_MASKS} from "../../../../patrol-evidence.mjs";
import {normalizePatrolEvidence,digestBytes,signEvidence} from "../../../../patrol-report.mjs";
export const runtime="nodejs";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")!=="image/jpeg")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",run=p.get("run")??"",id=p.get("request")??"",position=Number(p.get("position")),redactions=Number(p.get("redactions"));
 if(!isUuid(run)||run!==run.toLowerCase()||!isUuid(id)||id!==id.toLowerCase()||!p.has("redactions")||!Number.isInteger(position)||position<1||position>50||!Number.isInteger(redactions)||redactions<0||redactions>MAX_MASKS)return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 let jpeg:Buffer;try{jpeg=await normalizePatrolEvidence(await readBoundedBytes(request,MAX_EVIDENCE_INPUT));}catch{return evidenceError(400,"image");}
 const sha=digestBytes(jpeg),signature=signEvidence(key,["photo",ctx.actor,org,run,position,id,redactions,sha].join("|"));
 const {data,error}=await ctx.supabase.rpc("save_patrol_evidence",{p_org:org,p_run:run,p_position:position,p_request:id,p_jpeg_b64:jpeg.toString("base64"),p_redactions:redactions,p_signature:signature});
 if(error)return rpcEvidenceError(error);
 if(!data||data.run_id!==run||data.position!==position||data.request_id!==id||data.sha256!==sha)return evidenceError(503,"receipt");
 return Response.json({ok:true,receipt:{...data,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
}
