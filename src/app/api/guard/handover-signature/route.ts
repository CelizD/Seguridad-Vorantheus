import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,evidenceKey,privateHeaders,readBoundedBytes,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {sha256Pattern} from "../../../../patrol-evidence.mjs";
import {digestBytes,signEvidence} from "../../../../patrol-report.mjs";
import {SIGNATURE_VERSION,MAX_SIGNATURE_BYTES,validSignatureStrokes} from "../../../../handover-signature.mjs";
export const runtime="nodejs";
const uuid=(v:string)=>isUuid(v)&&v===v.toLowerCase();
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")!=="text/plain")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",handover=p.get("handover")??"",side=p.get("side")??"",id=p.get("request")??"",consent=p.get("consent");
 if(!uuid(handover)||!uuid(id)||(side!=="outgoing"&&side!=="incoming")||consent!==SIGNATURE_VERSION)return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 let strokes:string;try{strokes=new TextDecoder("utf-8",{fatal:true}).decode(await readBoundedBytes(request,MAX_SIGNATURE_BYTES));}catch{return evidenceError(400,"invalid");}
 if(!validSignatureStrokes(strokes))return evidenceError(400,"invalid");
 const sha=digestBytes(Buffer.from(strokes,"utf8")),signature=signEvidence(key,["handover-signature",ctx.actor,org,handover,side,id,consent,sha].join("|"));
 const {data,error}=await ctx.supabase.rpc("save_handover_signature",{p_org:org,p_handover:handover,p_side:side,p_request:id,p_strokes:strokes,p_consent:consent,p_signature:signature});
 if(error)return rpcEvidenceError(error);
 if(!data||data.handover_id!==handover||data.side!==side||data.request_id!==id||data.signature_sha256!==sha||data.consent_version!==consent||!sha256Pattern.test(data.snapshot_sha256)||!Number.isFinite(Date.parse(data.signed_at)))return evidenceError(503,"receipt");
 return Response.json({ok:true,receipt:{...data,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
}
