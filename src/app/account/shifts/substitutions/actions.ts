"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageShifts,canSuperviseShifts} from "../../../../attendance.mjs";
const path="/account/shifts/substitutions";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(f:FormData,status:string):never{
 const site=field(f,"site");redirect(path+"?status="+status+(isUuid(site)?"&site="+site:""));
}
async function context(f:FormData,manager:boolean){
 const {selected,supabase}=await loadContext();
 if(!selected||!(manager?canManageShifts(selected.role):canSuperviseShifts(selected.role)))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(f,"selection");
 return {org:selected.id,supabase};
}
export async function requestSubstitution(f:FormData){
 const {org,supabase}=await context(f,false),shift=field(f,"shift"),replacement=field(f,"replacement"),reason=field(f,"reason");
 if(!isUuid(shift)||!isUuid(replacement)||!["absence","availability","operational"].includes(reason))finish(f,"invalid");
 const {error}=await supabase.rpc("request_shift_substitution",{p_org:org,p_shift:shift,p_replacement:replacement,p_reason:reason});
 finish(f,error?"failed":"requested");
}
export async function decideSubstitution(f:FormData){
 const {org,supabase}=await context(f,true),id=field(f,"request"),decision=field(f,"decision");
 if(!isUuid(id)||!["approve","reject"].includes(decision))finish(f,"invalid");
 const {error}=await supabase.rpc("decide_shift_substitution",{p_org:org,p_request:id,p_approve:decision==="approve"});
 finish(f,error?"failed":decision==="approve"?"approved":"rejected");
}
