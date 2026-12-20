import { cookies } from "next/headers";
import { NextRequest,NextResponse } from "next/server";
import { authConfig,selectedOrganizationCookie } from "../../../../lib/config";
import { serverSupabase } from "../../../../lib/supabase";
import { readSmallJSON,hasTrustedOrigin } from "../../../../lib/guard-request";
import { validAttendanceRequest,matchesAttendanceReceipt } from "../../../../attendance-queue.mjs";
const headers={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache"};
const reject=(status:number,reason:string)=>NextResponse.json({ok:false,reason},{status,headers});
export async function POST(request:NextRequest){
 if(!hasTrustedOrigin(request)||request.headers.get("sec-fetch-site")==="cross-site"||request.headers.get("content-type")?.split(";")[0].trim()!=="application/json")return reject(403,"origin");
 if(!authConfig())return reject(503,"unavailable");
 let body:unknown;try{body=await readSmallJSON(request);}catch{return reject(400,"invalid");}
 if(!validAttendanceRequest(body))return reject(400,"invalid");
 const {operation:p,live,sample}=body;
 const supabase=await serverSupabase();
 const {data:{user},error:authError}=await supabase.auth.getUser();
 if(authError||!user||!user.email_confirmed_at||!user.email)return reject(401,"session");
 if(user.id.toLowerCase()!==p.userId||(await cookies()).get(selectedOrganizationCookie)?.value?.toLowerCase()!==p.organizationId)return reject(403,"scope");
 const {data,error}=await supabase.rpc("submit_attendance_operation",{p_org:p.organizationId,p_shift:p.shiftId,p_kind:p.kind,p_request:p.id,p_capture:p.capturedAt,p_live:live,p_lat:sample?.latitude??null,p_lon:sample?.longitude??null,p_accuracy:sample?.accuracy??null});
 if(error)return reject(error.code==="42501"?403:error.code==="22023"?409:503,error.code==="42501"?"scope":error.code==="22023"?"payload_conflict":"unavailable");
 const r=data?.[0];
 if(!r)return reject(503,"receipt");
 let receipt:unknown;
 try{receipt={id:r.request_id,userId:r.user_id,organizationId:r.organization_id,shiftId:r.shift_id,kind:r.kind,capturedAt:new Date(r.captured_at).toISOString(),receivedAt:new Date(r.received_at).toISOString(),status:r.status,reason:r.reason,eventId:r.event_id};}catch{return reject(503,"receipt");}
 if(!matchesAttendanceReceipt(p,receipt))return reject(503,"receipt");
 return NextResponse.json({ok:true,receipt},{headers});
}
