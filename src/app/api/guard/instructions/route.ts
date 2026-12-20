import {NextRequest,NextResponse} from "next/server";
import {cookies} from "next/headers";
import {authConfig,selectedOrganizationCookie} from "../../../../lib/config";
import {serverSupabase} from "../../../../lib/supabase";
import {hasTrustedOrigin,readSmallJSON} from "../../../../lib/guard-request";
import {matchesInstructionReceipt,validInstructionRequest} from "../../../../instructions.mjs";
const headers={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache","X-Content-Type-Options":"nosniff"};
const fail=(status:number,reason:string)=>NextResponse.json({ok:false,reason},{status,headers});
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return fail(403,"origin");
 if(!authConfig())return fail(503,"config");
 let p:unknown;try{p=await readSmallJSON(request);}catch{return fail(400,"invalid");}
 if(!validInstructionRequest(p))return fail(400,"invalid");
 const supabase=await serverSupabase(),{data:{user},error:authError}=await supabase.auth.getUser();
 if(authError||!user||!user.email_confirmed_at||!user.email)return fail(401,"session");
 if(user.id.toLowerCase()!==p.userId||(await cookies()).get(selectedOrganizationCookie)?.value?.toLowerCase()!==p.organizationId)return fail(403,"scope");
 const {data,error}=await supabase.rpc("acknowledge_instruction",{p_org:p.organizationId,p_instruction:p.instructionId,p_revision:p.revisionId});
 if(error)return error.code==="42501"?fail(403,"scope"):error.code==="40001"?fail(409,"stale"):error.code==="22023"?fail(400,"invalid"):fail(503,"unavailable");
 if(!matchesInstructionReceipt(p,data))return fail(503,"receipt");
 return NextResponse.json({ok:true,receipt:data},{headers});
}
