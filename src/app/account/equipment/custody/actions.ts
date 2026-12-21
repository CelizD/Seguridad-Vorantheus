"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
const path="/account/equipment/custody";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(asset:string,status:string):never{redirect(path+"?status="+status+(isUuid(asset)?"&asset="+asset:""));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),asset=field(f,"asset");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(asset))redirect("/account/equipment");
 if(selected.id!==field(f,"organization"))finish(asset,"selection");
 return {supabase,org:selected.id,asset};
}
const validCondition=(v:string)=>["good","worn","damaged"].includes(v);
export async function issueEquipment(f:FormData){
 const {supabase,org,asset}=await manager(f);
 const request=field(f,"request"),recipient=field(f,"recipient").split(":"),condition=field(f,"condition");
 const [kind,id]=recipient;
 if(!isUuid(request)||recipient.length!==2||!["guard","post"].includes(kind)||!isUuid(id)||!validCondition(condition))finish(asset,"invalid");
 const {error}=await supabase.rpc("issue_equipment",{p_org:org,p_asset:asset,p_request:request,p_guard:kind==="guard"?id:null,p_post:kind==="post"?id:null,p_condition:condition});
 finish(asset,error?.code==="55000"?"unavailable":error?"failed":"issued");
}
export async function returnEquipment(f:FormData){
 const {supabase,org,asset}=await manager(f),custody=field(f,"custody"),condition=field(f,"condition");
 if(!isUuid(custody)||!validCondition(condition))finish(asset,"invalid");
 const {error}=await supabase.rpc("return_equipment",{p_org:org,p_asset:asset,p_custody:custody,p_condition:condition});
 finish(asset,error?"failed":"returned");
}
