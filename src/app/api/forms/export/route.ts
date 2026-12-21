import {NextRequest} from "next/server";
import {hasTrustedOrigin} from "../../../../lib/guard-request";
import {evidenceContext,evidenceError,privateHeaders,rpcEvidenceError} from "../../../../lib/patrol-evidence-server";
import {isUuid} from "../../../../identity.mjs";
export const runtime="nodejs";
const uuid=(v:string)=>isUuid(v)&&v===v.toLowerCase();
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site")return evidenceError(403,"origin");
 const p=request.nextUrl.searchParams,org=p.get("org")??"",site=p.get("site")??"",response=p.get("response")??"";
 if(!uuid(site)||!uuid(response))return evidenceError(400,"invalid");
 const ctx=await evidenceContext(org);if(!ctx.ok)return evidenceError(ctx.status,ctx.reason);
 const {data,error}=await ctx.supabase.rpc("export_form_response",{p_org:org,p_site:site,p_response:response});
 if(error)return rpcEvidenceError(error);
 if(!data||data.format!=="vorantheus-form-response-v1"||data.response?.response_id!==response||data.response?.organization_id!==org||data.response?.site_id!==site||!Array.isArray(data.evidence))return evidenceError(503,"receipt");
 const body=JSON.stringify(data,null,2);
 if(new TextEncoder().encode(body).length>160000)return evidenceError(503,"file");
 return new Response(body,{headers:{...privateHeaders,"Content-Type":"application/json; charset=utf-8","Content-Disposition":'attachment; filename="formulario-'+response+'.json"'}});
}
