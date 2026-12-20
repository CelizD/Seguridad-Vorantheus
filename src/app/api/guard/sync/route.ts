import { cookies } from "next/headers";
import { NextRequest,NextResponse } from "next/server";
import { authConfig,selectedOrganizationCookie } from "../../../../lib/config";
import { serverSupabase } from "../../../../lib/supabase";
import { validCheckPayload,validIsoTime } from "../../../../guard-queue.mjs";
const headers={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache"};
const reject=(status:number,reason:string)=>NextResponse.json({ok:false,reason},{status,headers});
import { readSmallJSON,hasTrustedOrigin } from "../../../../lib/guard-request";
export async function POST(request:NextRequest){
  if(!hasTrustedOrigin(request)||
    request.headers.get("sec-fetch-site")==="cross-site"||
    request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return reject(403,"origin");
  if(!authConfig())return reject(503,"unavailable");
  let payload:unknown;
  try{payload=await readSmallJSON(request);}catch{return reject(400,"invalid");}
  if(!validCheckPayload(payload))return reject(400,"invalid");
  const supabase=await serverSupabase();
  const {data:{user},error:authError}=await supabase.auth.getUser();
  if(authError||!user||!user.email_confirmed_at||!user.email)return reject(401,"session");
  const selected=(await cookies()).get(selectedOrganizationCookie)?.value;
  if(user.id.toLowerCase()!==payload.userId||selected?.toLowerCase()!==payload.organizationId)return reject(403,"scope");
  const {data,error}=await supabase.rpc("submit_guard_connectivity_check",{
    p_org:payload.organizationId,p_client_id:payload.id,p_captured_at:payload.capturedAt,
  });
  if(error)return reject(error.code==="42501"?403:error.code==="22023"?409:503,error.code==="42501"?"scope":error.code==="22023"?"conflict":"unavailable");
  const receipt=data?.[0];
  if(!receipt||receipt.client_id!==payload.id||receipt.user_id!==payload.userId||receipt.organization_id!==payload.organizationId)return reject(503,"receipt");
  let receivedAt:string;
  try{receivedAt=new Date(receipt.received_at).toISOString();}catch{return reject(503,"receipt");}
  if(!validIsoTime(receivedAt))return reject(503,"receipt");
  return NextResponse.json({ok:true,receipt:{id:receipt.client_id,userId:receipt.user_id,organizationId:receipt.organization_id,receivedAt}},{headers});
}
