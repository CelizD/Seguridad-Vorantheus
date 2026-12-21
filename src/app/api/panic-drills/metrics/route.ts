import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {validDrillReportRange,validDrillMetricsExport} from "../../../../panic-drill-reports.mjs";
export const runtime="nodejs";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",site=p.get("site")??"",from=p.get("from")??"",until=p.get("until")??"";
 if(!isUuid(site)||site!==site.toLowerCase()||!validDrillReportRange(from,until)||[...p.keys()].some(k=>!["org","site","from","until"].includes(k))||["org","site","from","until"].some(k=>p.getAll(k).length!==1))return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("export_panic_drill_metrics",{p_org:org,p_site:site,p_from:from,p_until:until});
 if(error)return rpcEvidenceError(error);
 if(!validDrillMetricsExport(data,org,site,from,until))return evidenceError(503,"receipt");
 const body=JSON.stringify(data,null,2);
 if(new TextEncoder().encode(body).length>8192)return evidenceError(503,"file");
 return new Response(body,{headers:{...privateHeaders,"Content-Type":"application/json; charset=utf-8","Content-Disposition":'attachment; filename="metricas-simulacros-'+from+'-'+until+'.json"'}});
}
