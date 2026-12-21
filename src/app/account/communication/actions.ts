"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageChannels,normalizeChannel} from "../../../communication.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/communication?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageChannels(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function createChannel(f:FormData){
 const {supabase,org,site}=await manager(f),request=field(f,"request"),v=normalizeChannel(field(f,"code"),field(f,"kind"));
 if(!v||!isUuid(request))finish(site,"invalid");
 const {error}=await supabase.rpc("create_communication_channel",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_kind:v.kind});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error?"failed":"saved");
}
export async function archiveChannel(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"channel");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("archive_communication_channel",{p_org:org,p_site:site,p_channel:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"archived");
}
