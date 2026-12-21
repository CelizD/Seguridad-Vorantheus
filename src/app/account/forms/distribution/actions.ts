"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
async function context(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),template=field(f,"template"),version=field(f,"version"),versionId=field(f,"version_id");
 if(!selected||!["owner","admin"].includes(selected.role)||selected.id!==field(f,"organization")||![site,template,versionId].every(isUuid)||!/^\d{1,3}$/.test(version)||Number(version)<1||Number(version)>100)redirect("/account?status=forbidden");
 const finish=(status:string):never=>redirect("/account/forms/distribution?"+new URLSearchParams({site,template,version,status}));
 return {supabase,org:selected.id,site,template,versionId,finish};
}
export async function assignForm(f:FormData){
 const {supabase,org,site,template,versionId,finish}=await context(f),recipient=field(f,"recipient"),request=field(f,"request");
 if(!isUuid(recipient)||!isUuid(request))finish("invalid");
 const {error}=await supabase.rpc("assign_form",{p_org:org,p_site:site,p_template:template,p_version:versionId,p_recipient:recipient,p_request:request});
 finish(error?error.code==="42501"?"forbidden":error.code==="23505"?"conflict":"failed":"assigned");
}
export async function cancelForm(f:FormData){
 const {supabase,org,site,finish}=await context(f),assignment=field(f,"assignment");
 if(!isUuid(assignment)||field(f,"confirm")!=="yes")finish("invalid");
 const {error}=await supabase.rpc("cancel_form_assignment",{p_org:org,p_site:site,p_assignment:assignment});
 finish(error?error.code==="42501"?"forbidden":error.code==="55000"?"completed":"failed":"cancelled");
}
