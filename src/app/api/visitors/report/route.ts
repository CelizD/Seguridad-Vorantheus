import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {validVisitorReportRange,visitorReportState} from "../../../../visitor-reports.mjs";
export const runtime="nodejs";
const uuid=(v:string)=>isUuid(v)&&v===v.toLowerCase();
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",site=p.get("site")??"",from=p.get("from")??"",until=p.get("until")??"",post=p.get("post")??"",state=visitorReportState(p.get("state"));
 if(!uuid(site)||(post!==""&&!uuid(post))||!validVisitorReportRange(from,until)||!state)return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("export_visitor_preregistrations",{p_org:org,p_site:site,p_from:from,p_until:until,p_post:post||null,p_state:state});
 if(error)return rpcEvidenceError(error);
 if(!data||data.format!=="vorantheus-visitor-preregistration-v1"||data.organization_id!==org||data.site_id!==site||data.from!==from||data.until!==until||data.post_id!==(post||null)||data.state!==state||!Array.isArray(data.rows)||data.rows.length>500||data.summary?.matching!==data.rows.length||data.rows.some((r:Record<string,unknown>)=>!r||Object.hasOwn(r,"visitor_name")||Object.hasOwn(r,"reference_hash")||Object.hasOwn(r,"reference")))return evidenceError(503,"receipt");
 const body=JSON.stringify(data,null,2);
 if(new TextEncoder().encode(body).length>1000000)return evidenceError(503,"file");
 return new Response(body,{headers:{...privateHeaders,"Content-Type":"application/json; charset=utf-8","Content-Disposition":'attachment; filename="prerregistros-'+from+'-'+until+'.json"'}});
}
