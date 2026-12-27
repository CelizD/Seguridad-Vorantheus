import {NextRequest} from "next/server";
import {hasTrustedOrigin,readSmallJSON} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,evidenceKey,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {MAX_PATROL_PDF_BYTES,sha256Pattern,validReportMeta} from "../../../../patrol-evidence.mjs";
import {buildPatrolPdf,digestBytes,signEvidence} from "../../../../patrol-report.mjs";
export const runtime="nodejs";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return evidenceError(403,"origin");
 const key=evidenceKey();if(!key)return evidenceError(503,"config");
 let payload:unknown;try{payload=await readSmallJSON(request);}catch{return evidenceError(400,"invalid");}
 if(!payload||typeof payload!=="object"||Array.isArray(payload)||Object.keys(payload).length!==3)return evidenceError(400,"invalid");
 const {organizationId:org,runId:run,own}=payload as Record<string,unknown>;
 if(!isUuid(org)||!isUuid(run)||run!==run.toLowerCase()||typeof own!=="boolean")return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const prepare=await ctx.supabase.rpc("prepare_patrol_report",{p_org:org,p_run:run,p_own:own,p_signature:signEvidence(key,["prepare",ctx.actor,org,run,own].join("|"))});
 if(prepare.error)return rpcEvidenceError(prepare.error);
 if(validReportMeta(prepare.data?.report,run))return Response.json({ok:true,report:{...prepare.data.report,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
 if(!prepare.data?.manifest||prepare.data.manifest.run_id!==run||typeof prepare.data.manifest_sha256!=="string"||!sha256Pattern.test(prepare.data.manifest_sha256))return evidenceError(503,"receipt");
 let pdf:Buffer;try{pdf=(await buildPatrolPdf(prepare.data.manifest)).bytes;}catch{return evidenceError(503,"pdf");}
 const manifestSha=prepare.data.manifest_sha256,sha=digestBytes(pdf);
 const commit=await ctx.supabase.rpc("commit_patrol_report",{p_org:org,p_run:run,p_own:own,p_manifest_sha256:manifestSha,p_pdf_b64:pdf.toString("base64"),p_signature:signEvidence(key,["commit",ctx.actor,org,run,own,manifestSha,sha].join("|"))});
 if(commit.error)return rpcEvidenceError(commit.error);
 if(!validReportMeta(commit.data,run))return evidenceError(503,"receipt");
 return Response.json({ok:true,report:{...commit.data,userId:ctx.actor,organizationId:org}},{headers:privateHeaders});
}
export async function GET(request:NextRequest){
 if(request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",run=p.get("run")??"",own=p.get("own");
 if([...p.keys()].length!==3||["org","run","own"].some(k=>p.getAll(k).length!==1))return evidenceError(404,"not_found");
 if(!isUuid(run)||run!==run.toLowerCase()||!["true","false"].includes(own??""))return evidenceError(404,"not_found");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("get_patrol_report_file",{p_org:org,p_run:run,p_own:own==="true"});
 const b64=data?.pdf_b64;
 if(error||!validReportMeta(data,run)||typeof b64!=="string"||b64.length>5500000)return evidenceError(404,"not_found");
 const bytes=Buffer.from(b64,"base64");
 if(bytes.length!==data.size_bytes||bytes.length>MAX_PATROL_PDF_BYTES||digestBytes(bytes)!==data.sha256)return evidenceError(503,"receipt");
 return new Response(new Uint8Array(bytes),{headers:{...privateHeaders,"Content-Type":"application/pdf","Content-Disposition":'attachment; filename="rondin-'+run+'.pdf"',"Content-Length":String(bytes.length)}});
}
