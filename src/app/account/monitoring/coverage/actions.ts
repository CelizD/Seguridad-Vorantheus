"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {monitoringPage} from "../../../../monitoring.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function saveCoverageTarget(f:FormData){
 const path="/account/monitoring/coverage";
 const {selected,supabase}=await loadContext();
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 const site=field(f,"site"),post=field(f,"post"),raw=field(f,"required"),remove=field(f,"remove")==="true",page=monitoringPage(field(f,"page"));
 const finish=(status:string)=>redirect(path+"?"+new URLSearchParams({status,...(isUuid(site)?{site,page:String(page)}:{})}));
 if(field(f,"organization")!==selected.id)finish("selection");
 if(!isUuid(site)||!isUuid(post)||(!remove&&(!/^\d{1,4}$/.test(raw)||Number(raw)<1||Number(raw)>1000)))finish("invalid");
 const {error}=await supabase.rpc("set_coverage_target",{p_org:selected.id,p_site:site,p_post:post,p_required:remove?null:Number(raw)});
 finish(error?"failed":"saved");
}
