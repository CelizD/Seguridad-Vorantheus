"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageIntegrationDrafts,normalizeIntegrationDraft} from "../../../integrations.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/integrations?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function owner(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageIntegrationDrafts(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function createDraft(f:FormData){
 const {supabase,org,site}=await owner(f),request=field(f,"request"),v=normalizeIntegrationDraft(field(f,"code"),field(f,"provider"),field(f,"purpose"),field(f,"mode"));
 if(!v||!isUuid(request)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("create_integration_draft",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_provider:v.provider,p_purpose:v.purpose,p_mode:v.mode});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function archiveDraft(f:FormData){
 const {supabase,org,site}=await owner(f),id=field(f,"draft");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("archive_integration_draft",{p_org:org,p_site:site,p_draft:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"archived");
}
