import {NextRequest} from "next/server";
import {hasTrustedOrigin,readSmallJSON} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,evidenceKey,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {MAX_PATROL_PDF_BYTES,sha256Pattern} from "../../../../patrol-evidence.mjs";
import {buildHandoverMaster} from "../../../../handover-master.mjs";
import {validMasterMeta} from "../../../../handover-master-meta.mjs";
import {digestBytes,signEvidence} from "../../../../patrol-report.mjs";
export const runtime="nodejs";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 let payload:unknown;try{payload=await readSmallJSON(request);}catch{return evidenceError(400,"invalid");}
 if(!payload||typeof payload!=="object"||Array.isArray(payload)||Object.keys(payload).length!==3)return evidenceError(400,"invalid");
 const {organizationId:org,handoverId:id,reviewed}=payload as Record<string,unknown>;
 if(reviewed!==true||!isUuid(org)||!isUuid(id)||id!==id.toLowerCase())return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const prepared=await ctx.supabase.rpc("prepare_handover_master",{p_org:org,p_handover:id,p_signature:signEvidence(key,["master-prepare",ctx.actor,org,id].join("|"))});
 if(prepared.error)return rpcEvidenceError(prepared.error);
 if(validMasterMeta(prepared.data?.report,id))return Response.json({ok:true,report:{...prepared.data.report,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
 if(!prepared.data?.manifest||prepared.data.manifest.handover_id!==id||!sha256Pattern.test(prepared.data.manifest_sha256))return evidenceError(503,"receipt");
 let pdf:Buffer;try{pdf=(await buildHandoverMaster(prepared.data.manifest)).bytes;}catch{return evidenceError(503,"pdf");}
 const mh=prepared.data.manifest_sha256,sha=digestBytes(pdf);
 const commit=await ctx.supabase.rpc("commit_handover_master",{p_org:org,p_handover:id,p_manifest_sha256:mh,p_pdf_b64:pdf.toString("base64"),p_signature:signEvidence(key,["master-commit",ctx.actor,org,id,mh,sha].join("|"))});
 if(commit.error)return rpcEvidenceError(commit.error);
 if(!validMasterMeta(commit.data,id))return evidenceError(503,"receipt");
 return Response.json({ok:true,report:{...commit.data,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
}
export async function GET(request:NextRequest){
 if(request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",id=p.get("handover")??"";
 if(!isUuid(id)||id!==id.toLowerCase())return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("get_handover_master_file",{p_org:org,p_handover:id,p_signature:signEvidence(key,["master-read",ctx.actor,org,id].join("|"))});
 if(error)return rpcEvidenceError(error);if(!data)return evidenceError(404,"missing");
 const b64:unknown=data.pdf_b64;
 if(!validMasterMeta(data,id)||typeof b64!=="string"||b64.length>5500000)return evidenceError(503,"file");
 const bytes=Buffer.from(b64,"base64");
 if(bytes.length!==data.size_bytes||bytes.length>MAX_PATROL_PDF_BYTES||bytes.subarray(0,5).toString()!=="%PDF-"||digestBytes(bytes)!==data.sha256)return evidenceError(503,"file");
 return new Response(new Uint8Array(bytes),{headers:{...privateHeaders,"Content-Type":"application/pdf","Content-Disposition":'attachment; filename="turno-maestro-'+id+'.pdf"',"Content-Length":String(bytes.length)}});
}
