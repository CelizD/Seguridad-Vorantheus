import {cookies} from "next/headers";
import {NextRequest,NextResponse} from "next/server";
import {authConfig,selectedOrganizationCookie} from "../../../../lib/config";
import {serverSupabase} from "../../../../lib/supabase";
import {readSmallJSON,hasTrustedOrigin} from "../../../../lib/guard-request";
import {validPatrolOperation,matchesPatrolReceipt} from "../../../../patrol-execution.mjs";
import {validIsoTime} from "../../../../guard-queue.mjs";
import {parsePointQr} from "../../../../patrol.mjs";
const headers={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache"};
const reject=(status:number,reason:string)=>NextResponse.json({ok:false,reason},{status,headers});
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return reject(403,"origin");
 if(!authConfig())return reject(503,"unavailable");
 let p:unknown;try{p=await readSmallJSON(request);}catch{return reject(400,"invalid");}
 let capturedAt:string|null=null,offline=false;
 if(p&&typeof p==="object"&&"operation" in p){
  const wrapper=p as Record<string,unknown>;
  if(Object.keys(wrapper).length!==3||typeof wrapper.offline!=="boolean"||!validIsoTime(wrapper.capturedAt)||typeof wrapper.capturedAt!=="string")return reject(400,"invalid");
  capturedAt=wrapper.capturedAt;offline=wrapper.offline;p=wrapper.operation;
 }
 if(!validPatrolOperation(p)||(p.kind==="start"&&offline))return reject(400,"invalid");
 const supabase=await serverSupabase();
 const {data:{user},error:authError}=await supabase.auth.getUser();
 if(authError||!user||!user.email_confirmed_at||!user.email)return reject(401,"session");
 if(user.id.toLowerCase()!==p.userId||(await cookies()).get(selectedOrganizationCookie)?.value?.toLowerCase()!==p.organizationId)return reject(403,"scope");
 const base={id:p.id,userId:user.id.toLowerCase(),organizationId:p.organizationId,kind:p.kind};
 let receipt:unknown,error:{code?:string}|null=null;
 if(p.kind==="start"){
  const result=await supabase.rpc("start_patrol_run",{p_org:p.organizationId,p_shift:p.shiftId,p_route:p.routeId,p_revision:p.revisionId,p_request:p.id});error=result.error;
  receipt={...base,runId:result.data,status:"in_progress"};
 }else if(p.kind==="visit"){
  const args={p_org:p.organizationId,p_run:p.runId,p_expected:p.position,p_code:parsePointQr(p.qr),p_request:p.id,p_lat:p.sample?.latitude??null,p_lon:p.sample?.longitude??null,p_accuracy:p.sample?.accuracy??null};
  const result=capturedAt?await supabase.rpc("sync_patrol_visit",{...args,p_captured_at:capturedAt,p_offline:offline}):await supabase.rpc("visit_patrol_point",args);error=result.error;
  const row=result.data?.[0];try{if(row)receipt={...base,runId:p.runId,position:row.step_position,visitId:row.visit_id,recordedAt:new Date(row.recorded_at).toISOString(),locationStatus:row.location_status,...(capturedAt?{capturedAt:new Date(row.captured_at).toISOString(),captureSource:row.capture_source}:{})};}catch{}
 }else{
  const result=await supabase.rpc("finish_patrol_run",{p_org:p.organizationId,p_run:p.runId,p_request:p.id,p_complete:p.complete});error=result.error;
  receipt={...base,runId:p.runId,status:result.data};
 }
 if(error){
  if(error.code==="42501")return reject(403,"scope");
  if(error.code==="22023")return reject(409,p.kind==="visit"?"qr_or_request":"invalid");
  if(error.code==="40001")return reject(409,"stale");
  if(error.code==="55000")return reject(409,"state");
  if(error.code==="54000")return reject(409,"limit");
  return reject(503,"unavailable");
 }
 if(!matchesPatrolReceipt(p,receipt))return reject(503,"receipt");
 return NextResponse.json({ok:true,receipt},{headers});
}
