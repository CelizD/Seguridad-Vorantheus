"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {SHIFT_ZONES,validLocalMinute} from "../../../../attendance.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/supervisions/findings?status="+status+(isUuid(site)?"&site="+site:""));}
async function scope(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 if(!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site,role:selected.role};
}
function outcome(site:string,code:string|undefined,success:string):never{
 if(code==="42501")redirect("/account?status=forbidden");
 finish(site,code==="23505"?"duplicate":code==="22023"?"invalid":code==="55000"?"state":code?"failed":success);
}
export async function createFinding(f:FormData){
 const {supabase,org,site}=await scope(f),report=field(f,"report"),item=field(f,"item"),severity=field(f,"severity"),description=field(f,"description").trim();
 if(!isUuid(report)||!["presence","uniform","logbook","equipment","site_condition"].includes(item)||!["low","medium","high"].includes(severity)||!description||description.length>500)finish(site,"invalid");
 const {error}=await supabase.rpc("create_supervision_finding",{p_org:org,p_site:site,p_report:report,p_item:item,p_severity:severity,p_description:description});
 outcome(site,error?.code,"created");
}
export async function transitionFinding(f:FormData){
 const {supabase,org,site,role}=await scope(f),finding=field(f,"finding"),request=field(f,"request"),action=field(f,"action"),note=field(f,"note").trim();
 const responsible=field(f,"responsible"),due=field(f,"due"),zone=field(f,"zone"),revision=field(f,"revision");
 if(!["assign","submit","verify","reopen"].includes(action)||!isUuid(finding)||!isUuid(request)||!note||note.length>500||!/^\d{1,10}$/.test(revision)||Number(revision)>2147483647)finish(site,"invalid");
 if(action==="submit"?role!=="supervisor":!["owner","admin"].includes(role))redirect("/account?status=forbidden");
 if(action==="assign"&&(!isUuid(responsible)||!validLocalMinute(due)||!SHIFT_ZONES.includes(zone)))finish(site,"invalid");
 const {error}=await supabase.rpc("transition_supervision_finding",{p_org:org,p_site:site,p_finding:finding,p_request:request,p_action:action,p_note:note,p_responsible:action==="assign"?responsible:null,p_due:action==="assign"?due:null,p_zone:action==="assign"?zone:null,p_expected_revision:Number(revision)});
 outcome(site,error?.code,"updated");
}
