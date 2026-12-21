import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
import {validVehicleReportRange,vehicleReportState,validVehicleReportType,validVehicleReportUsage} from "../../../../vehicle-reports.mjs";
export const runtime="nodejs";
const uuid=(v:string)=>isUuid(v)&&v===v.toLowerCase();
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",site=p.get("site")??"",from=p.get("from")??"",until=p.get("until")??"",post=p.get("post")??"",state=vehicleReportState(p.get("state")),type=p.get("type")??"",usage=p.get("usage")??"";
 if(!uuid(site)||(post!==""&&!uuid(post))||!validVehicleReportRange(from,until)||!state||!validVehicleReportType(type)||!validVehicleReportUsage(usage))return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("export_vehicle_movements",{p_org:org,p_site:site,p_from:from,p_until:until,p_post:post||null,p_state:state,p_type:type||null,p_usage:usage||null});
 if(error)return rpcEvidenceError(error);
 if(!data||Object.keys(data).some(k=>!["format","organization_id","site_id","from","until","post_id","state","vehicle_type","usage_type","as_of","offset","summary","rows"].includes(k))||!data.summary||Object.keys(data.summary).some(k=>!["total","present","departed","linked","legacy","matching","current_present"].includes(k))||data.format!=="vorantheus-vehicle-movements-v1"||data.organization_id!==org||data.site_id!==site||data.from!==from||data.until!==until||data.post_id!==(post||null)||data.state!==state||data.vehicle_type!==(type||null)||data.usage_type!==(usage||null)||!Array.isArray(data.rows)||data.rows.length>500||data.summary?.matching!==data.rows.length||data.rows.some((r:Record<string,unknown>)=>!r||Object.keys(r).some(k=>!["movement_id","vehicle_id","vehicle_type","usage_type","post_id","post_name","entered_at","exited_at","linked","access_validation","state","duration_seconds"].includes(k))))return evidenceError(503,"receipt");
 const body=JSON.stringify(data,null,2);
 if(new TextEncoder().encode(body).length>1000000)return evidenceError(503,"file");
 return new Response(body,{headers:{...privateHeaders,"Content-Type":"application/json; charset=utf-8","Content-Disposition":'attachment; filename="movimientos-vehiculos-'+from+'-'+until+'.json"'}});
}
