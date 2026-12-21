"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES,validLocalMinute} from "../../../../attendance.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/supervisions/visits?status="+status+(isUuid(site)?"&site="+site:""));}
async function scope(f:FormData,roles:string[]){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!roles.includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 if(!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
function result(site:string,code:string|undefined,success:string):never{
 if(code==="42501")redirect("/account?status=forbidden");
 finish(site,code==="23P01"?"overlap":code==="22023"||code==="23505"?"invalid":code==="55000"?"unavailable":code?"failed":success);
}
export async function planVisit(f:FormData){
 const {supabase,org,site}=await scope(f,["owner","admin"]),request=field(f,"request"),supervisor=field(f,"supervisor"),start=field(f,"start"),end=field(f,"end"),zone=field(f,"zone");
 if(!isUuid(request)||!isUuid(supervisor)||!validLocalMinute(start)||!validLocalMinute(end)||!SHIFT_ZONES.includes(zone))finish(site,"invalid");
 const {error}=await supabase.rpc("plan_supervision_visit",{p_org:org,p_site:site,p_supervisor:supervisor,p_request:request,p_start:start,p_end:end,p_zone:zone});
 result(site,error?.code,"planned");
}
export async function cancelVisit(f:FormData){
 const {supabase,org,site}=await scope(f,["owner","admin"]),visit=field(f,"visit");
 if(!isUuid(visit)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("cancel_supervision_visit",{p_org:org,p_site:site,p_visit:visit});
 result(site,error?.code,"cancelled");
}
export async function completeVisit(f:FormData){
 const {supabase,org,site}=await scope(f,["supervisor"]),visit=field(f,"visit"),request=field(f,"request");
 const v=["presence","uniform","logbook","equipment","site_condition"].map(k=>field(f,k));
 if(!isUuid(visit)||!isUuid(request)||v.some(x=>!["ok","issue","not_checked"].includes(x))||v.every(x=>x==="not_checked"))finish(site,"invalid");
 const {error}=await supabase.rpc("complete_supervision_visit",{p_org:org,p_site:site,p_visit:visit,p_request:request,p_presence:v[0],p_uniform:v[1],p_logbook:v[2],p_equipment:v[3],p_site_condition:v[4]});
 result(site,error?.code,"completed");
}
