"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
const path="/account/equipment/losses";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(asset:string,status:string):never{redirect(path+"?status="+status+"&asset="+asset);}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),asset=field(f,"asset");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(asset))redirect("/account/equipment");
 if(selected.id!==field(f,"organization"))finish(asset,"selection");
 return {supabase,org:selected.id,asset};
}
export async function reportLoss(f:FormData){
 const {supabase,org,asset}=await manager(f),request=field(f,"request"),kind=field(f,"kind");
 if(!isUuid(request)||!["missing","suspected_theft"].includes(kind))finish(asset,"invalid");
 const {error}=await supabase.rpc("report_equipment_loss",{p_org:org,p_asset:asset,p_request:request,p_kind:kind});
 finish(asset,error?.code==="55000"?"unavailable":error?"failed":"reported");
}
export async function recoverEquipment(f:FormData){
 const {supabase,org,asset}=await manager(f),loss=field(f,"loss"),condition=field(f,"condition");
 if(!isUuid(loss)||!["good","worn","damaged"].includes(condition)||field(f,"confirmed")!=="yes")finish(asset,"invalid");
 const {error}=await supabase.rpc("recover_equipment",{p_org:org,p_asset:asset,p_loss:loss,p_condition:condition});
 finish(asset,error?"failed":"recovered");
}
