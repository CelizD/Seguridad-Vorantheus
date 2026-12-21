import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {validEmergencyReportDays,validEmergencyReport} from "../../../../emergencies.mjs";
export const runtime="nodejs";
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",site=p.get("site")??"",days=p.get("days")??"";
 if(!isUuid(org)||org!==org.toLowerCase()||!isUuid(site)||site!==site.toLowerCase()||!validEmergencyReportDays(days)||[...p.keys()].some(k=>!["org","site","days"].includes(k))||["org","site","days"].some(k=>p.getAll(k).length!==1))return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("export_emergency_simulation_report",{p_org:org,p_site:site,p_days:Number(days)});
 if(error)return rpcEvidenceError(error);
 if(!validEmergencyReport(data,org,site,Number(days)))return evidenceError(503,"receipt");
 const body=JSON.stringify(data,null,2);
 if(new TextEncoder().encode(body).length>8192)return evidenceError(503,"file");
 return new Response(body,{headers:{...privateHeaders,"Content-Type":"application/json; charset=utf-8","Content-Disposition":'attachment; filename="emergencias-simuladas-'+days+'-dias.json"'}});
}
