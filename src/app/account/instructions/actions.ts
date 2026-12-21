"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageInstructions,validInstructionContent} from "../../../instructions.mjs";
const field=(f:FormData,key:string)=>{const v=f.get(key);return typeof v==="string"?v:"";};
const status=(e:{code?:string}|null)=>!e?"saved":e.code==="40001"?"stale":e.code==="22023"?"invalid":e.code==="23505"?"duplicate":"failed";
function destination(site:string,id:string,code:string):never{
 redirect(isUuid(id)?"/account/instructions/"+id+"?status="+code:"/account/instructions?status="+code+(isUuid(site)?"&site="+site:""));
}
async function manager(f:FormData){
 const {supabase,selected}=await loadContext(),site=field(f,"site"),id=field(f,"instruction");
 if(!selected||!canManageInstructions(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/account/instructions?status=selection");
 if(!isUuid(site))destination("","","invalid");
 return {supabase,org:selected.id,site,id};
}
export async function publishInstruction(f:FormData){
 const {supabase,org,site,id}=await manager(f);
 const post=field(f,"post"),expected=field(f,"expected"),active=field(f,"expected_active"),request=field(f,"request"),title=field(f,"title").trim(),body=field(f,"body").trim(),priority=field(f,"priority");
 if((post&&!isUuid(post))||(id&&(!isUuid(id)||!isUuid(expected)||!["true","false"].includes(active)))||(!id&&(expected||active))||!isUuid(request)||!validInstructionContent(title,body,priority)||field(f,"confirm")!=="yes")destination(site,id,"invalid");
 const {data,error}=await supabase.rpc("publish_instruction",{p_org:org,p_site:site,p_post:post||null,p_instruction:id||null,p_expected:expected||null,p_expected_active:id?active==="true":null,p_request:request,p_title:title,p_body:body,p_priority:priority});
 destination(site,!error&&isUuid(data)?data:id,status(error));
}
export async function archiveInstruction(f:FormData){
 const {supabase,org,site,id}=await manager(f),expected=field(f,"expected");
 if(!isUuid(id)||!isUuid(expected)||field(f,"confirm")!=="yes")destination(site,id,"invalid");
 const {error}=await supabase.rpc("archive_instruction",{p_org:org,p_instruction:id,p_expected:expected});
 destination(site,id,error?status(error):"archived");
}
