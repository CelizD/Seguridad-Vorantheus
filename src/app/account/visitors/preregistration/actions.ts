"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES,validLocalMinute} from "../../../../attendance.mjs";
import {validPreregistrationName} from "../../../../visitors.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/visitors/preregistration?"+new URLSearchParams({site,status}));}
async function scope(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!["owner","admin"].includes(selected.role)||!isUuid(site))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 return {supabase,org:selected.id,site};
}
function result(site:string,code:string|undefined,success:string):never{
 if(code==="42501")redirect("/account?status=forbidden");
 finish(site,code==="22023"?"invalid":code==="23505"?"conflict":code==="55000"?"unavailable":code?"failed":success);
}
export async function createPreregistration(f:FormData){
 const {supabase,org,site}=await scope(f),post=field(f,"post"),request=field(f,"request"),name=field(f,"name"),purpose=field(f,"purpose"),start=field(f,"start"),end=field(f,"end"),zone=field(f,"zone");
 if(!isUuid(post)||!isUuid(request)||!validPreregistrationName(name,purpose)||!validLocalMinute(start)||!validLocalMinute(end)||!SHIFT_ZONES.includes(zone))finish(site,"invalid");
 const {error}=await supabase.rpc("create_visitor_preregistration",{p_org:org,p_site:site,p_post:post,p_request:request,p_name:name.trim(),p_purpose:purpose,p_start:start,p_end:end,p_zone:zone});
 result(site,error?.code,"created");
}
export async function cancelPreregistration(f:FormData){
 const {supabase,org,site}=await scope(f),id=field(f,"preregistration");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("cancel_visitor_preregistration",{p_org:org,p_site:site,p_preregistration:id});
 result(site,error?.code,"cancelled");
}
