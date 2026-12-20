"use server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { loadContext } from "../../../lib/context";
import { isUuid } from "../../../identity.mjs";
import { canManageShifts,canMarkAttendance,SHIFT_ZONES,validLocalMinute,validGpsSample,validSiteLocation,validDateRange,type GpsSample } from "../../../attendance.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
async function manager(f:FormData,path:string){
 const {supabase,selected}=await loadContext();
 if(!selected||!canManageShifts(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect(path+"?status=selection");
 return {supabase,org:selected.id};
}
function finish(path:string,status:string,form?:FormData):never{
 const from=form?field(form,"from"):"",to=form?field(form,"to"):"";
 redirect(path+"?status="+status+(validDateRange(from,to)?"&from="+from+"&to="+to:""));
}
export async function scheduleShift(form:FormData){
 const path="/account/shifts",{supabase,org}=await manager(form,path);
 const assignment=field(form,"assignment").split(":"),start=field(form,"start"),end=field(form,"end"),zone=field(form,"zone"),grace=field(form,"grace");
 if(assignment.length!==2||!isUuid(assignment[0])||!isUuid(assignment[1])||!validLocalMinute(start)||!validLocalMinute(end)||!SHIFT_ZONES.includes(zone)||!/^\d{1,2}$/.test(grace)||Number(grace)>60)finish(path,"invalid",form);
 const {error}=await supabase.rpc("schedule_work_shift",{p_org:org,p_user:assignment[0],p_post:assignment[1],p_start:start,p_end:end,p_zone:zone,p_grace:Number(grace)});
 finish(path,error?.code==="23P01"?"overlap":error?"failed":"scheduled",form);
}
export async function cancelShift(form:FormData){
 const path="/account/shifts",{supabase,org}=await manager(form,path),id=field(form,"shift");
 if(!isUuid(id))finish(path,"invalid",form);
 const {error}=await supabase.rpc("cancel_work_shift",{p_org:org,p_shift:id});
 finish(path,error?"failed":"cancelled",form);
}
export async function saveLocation(form:FormData){
 const path="/account/shifts/locations",{supabase,org}=await manager(form,path);
 const site=field(form,"site"),remove=field(form,"remove")==="true";
 const a=field(form,"latitude"),b=field(form,"longitude"),r=field(form,"radius"),lat=Number(a),lon=Number(b),radius=Number(r);
 if(!isUuid(site)||(!remove&&(!a.trim()||!b.trim()||!r.trim()||!validSiteLocation(lat,lon,radius))))finish(path,"invalid");
 const {error}=await supabase.rpc("set_attendance_location",{p_org:org,p_site:site,p_lat:remove?null:lat,p_lon:remove?null:lon,p_radius:remove?null:radius});
 finish(path,error?"failed":"saved");
}
export type AttendanceResult={ok:true;recordedAt:string;locationStatus:string}|{ok:false;reason:string};
export async function markAttendance(input:{organization:string;actor:string;shift:string;kind:"in"|"out";requestId:string;sample:GpsSample|null}):Promise<AttendanceResult>{
 if(!input||!isUuid(input.organization)||!isUuid(input.actor)||!isUuid(input.shift)||!isUuid(input.requestId)||!["in","out"].includes(input.kind)||(input.sample!==null&&!validGpsSample(input.sample)))return {ok:false,reason:"invalid"};
 const {supabase,selected,user}=await loadContext();
 if(!selected||selected.id!==input.organization||user.id!==input.actor||!canMarkAttendance(selected.role))return {ok:false,reason:"forbidden"};
 const {data,error}=await supabase.rpc("submit_attendance",{p_org:selected.id,p_shift:input.shift,p_kind:input.kind,p_request:input.requestId,p_lat:input.sample?.latitude??null,p_lon:input.sample?.longitude??null,p_accuracy:input.sample?.accuracy??null});
 const row=data?.[0];
 if(error||!row||typeof row.recorded_at!=="string"||row.kind!==input.kind)return {ok:false,reason:error?.code==="42501"?"forbidden":error?.code==="22023"?"conditions":"failed"};
 revalidatePath("/account/shifts/mine");
 revalidatePath("/guard/shifts");
 return {ok:true,recordedAt:row.recorded_at,locationStatus:row.location_status};
}
