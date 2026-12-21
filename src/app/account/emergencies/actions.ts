"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageEmergencyPoints} from "../../../emergencies.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/emergencies?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageEmergencyPoints(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function registerPoint(f:FormData){
 const {supabase,org,site}=await manager(f),post=field(f,"post"),request=field(f,"request");
 if(!isUuid(post)||!isUuid(request)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("register_emergency_coordination_point",{p_org:org,p_site:site,p_post:post,p_request:request});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function retirePoint(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"point");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("retire_emergency_coordination_point",{p_org:org,p_site:site,p_point:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"retired");
}
