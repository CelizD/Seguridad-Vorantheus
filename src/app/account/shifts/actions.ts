"use server";
import { redirect } from "next/navigation";
import { loadContext } from "../../../lib/context";
import { isUuid } from "../../../identity.mjs";
import { canManageShifts,SHIFT_ZONES,validLocalMinute,validSiteLocation,validDateRange } from "../../../attendance.mjs";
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
export async function reviewAttendance(form:FormData){
 const path="/account/shifts/sync",{supabase,org}=await manager(form,path);
 const operation=field(form,"operation"),decision=field(form,"decision");
 if(!isUuid(operation)||!["approve","reject"].includes(decision))finish(path,"invalid");
 const {data,error}=await supabase.rpc("review_attendance_operation",{p_org:org,p_operation:operation,p_approve:decision==="approve"});
 finish(path,error?"failed":data==="confirmed"?"confirmed":data==="rejected"?"rejected":data==="conflict"?"conflict":"failed");
}
