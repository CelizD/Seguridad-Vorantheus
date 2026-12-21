"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
async function context(f:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/guard/handovers?status=selection");
 const request=field(f,"request");
 if(!isUuid(request))redirect("/guard/handovers?status=invalid");
 return {supabase,org:selected.id,request};
}
function finish(error:{code?:string}|null):never{
 redirect("/guard/handovers?status="+(!error?"saved":error.code==="55000"||error.code==="23505"?"stale":error.code==="22023"?"invalid":"failed"));
}
export async function prepareHandover(f:FormData){
 const {supabase,org,request}=await context(f),outgoing=field(f,"outgoing"),incoming=field(f,"incoming");
 if(!isUuid(outgoing)||!isUuid(incoming)||outgoing===incoming)finish({code:"22023"});
 const {error}=await supabase.rpc("prepare_shift_handover",{p_org:org,p_outgoing:outgoing,p_incoming:incoming,p_request:request});finish(error);
}
export async function acknowledgeHandover(f:FormData){
 const {supabase,org,request}=await context(f),incoming=field(f,"incoming"),handover=field(f,"handover");
 if(!isUuid(incoming)||!isUuid(handover)||field(f,"confirm")!=="yes")finish({code:"22023"});
 const {error}=await supabase.rpc("acknowledge_shift_handover",{p_org:org,p_incoming:incoming,p_handover:handover,p_request:request});finish(error);
}
