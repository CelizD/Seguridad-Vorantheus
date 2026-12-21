"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/supervisions?status="+status+(isUuid(site)?"&site="+site:""));}
export async function submitSupervision(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),request=field(f,"request");
 if(!selected||!["owner","admin","supervisor"].includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 const values=["presence","uniform","logbook","equipment","site_condition"].map(k=>field(f,k));
 if(!isUuid(site)||!isUuid(request)||values.some(v=>!["ok","issue","not_checked"].includes(v))||values.every(v=>v==="not_checked"))finish(site,"invalid");
 const {error}=await supabase.rpc("submit_supervision",{p_org:selected.id,p_site:site,p_request:request,p_presence:values[0],p_uniform:values[1],p_logbook:values[2],p_equipment:values[3],p_site_condition:values[4]});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="22023"?"invalid":error?"failed":"saved");
}
