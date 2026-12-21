"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../../lib/context";
import {isUuid} from "../../../../../identity.mjs";
import {validDate,SHIFT_ZONES} from "../../../../../attendance.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function saveWeeklySlot(f:FormData){
 const path="/account/monitoring/coverage/calendar",{selected,supabase}=await loadContext();
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 const site=field(f,"site"),post=field(f,"post"),from=field(f,"from"),zone=field(f,"zone"),day=field(f,"day"),hour=field(f,"hour"),required=field(f,"required"),op=field(f,"operation");
 const finish=(status:string)=>redirect(path+"?"+new URLSearchParams({status,...(isUuid(site)&&isUuid(post)?{site,post}:{}),...(validDate(from)?{from}:{})}));
 if(field(f,"organization")!==selected.id)finish("selection");
 if(!isUuid(site)||!isUuid(post)||!validDate(from)||!SHIFT_ZONES.includes(zone)||!/^[1-7]$/.test(day)||!/^\d{1,2}$/.test(hour)||Number(hour)>23||!["set","remove"].includes(op)||(op==="set"&&(!/^\d{1,4}$/.test(required)||Number(required)>1000)))finish("invalid");
 const {error}=await supabase.rpc("set_coverage_weekly_slot",{p_org:selected.id,p_site:site,p_post:post,p_day:Number(day),p_hour:Number(hour),p_zone:zone,p_required:op==="remove"?null:Number(required)});
 finish(error?"failed":"saved");
}
