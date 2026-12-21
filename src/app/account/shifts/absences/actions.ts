"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageShifts,canSuperviseShifts,validDate} from "../../../../attendance.mjs";
const path="/account/shifts/absences";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(f:FormData,status:string):never{
 const site=field(f,"site"),from=field(f,"from"),to=field(f,"to");
 redirect(path+"?status="+status+(isUuid(site)?"&site="+site:"")+(validDate(from)&&validDate(to)?"&from="+from+"&to="+to:""));
}
async function context(f:FormData,manager:boolean){
 const {selected,supabase}=await loadContext();
 if(!selected||!(manager?canManageShifts(selected.role):canSuperviseShifts(selected.role)))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(f,"selection");
 return {org:selected.id,supabase};
}
export async function recordAbsence(f:FormData){
 const {org,supabase}=await context(f,false),shift=field(f,"shift"),category=field(f,"category");
 if(!isUuid(shift)||!["unexcused","leave","incapacity","other"].includes(category))finish(f,"invalid");
 const {error}=await supabase.rpc("record_shift_absence",{p_org:org,p_shift:shift,p_category:category});
 finish(f,error?"failed":"recorded");
}
export async function withdrawAbsence(f:FormData){
 const {org,supabase}=await context(f,true),absence=field(f,"absence");
 if(!isUuid(absence))finish(f,"invalid");
 const {error}=await supabase.rpc("withdraw_shift_absence",{p_org:org,p_absence:absence});
 finish(f,error?"failed":"withdrawn");
}
