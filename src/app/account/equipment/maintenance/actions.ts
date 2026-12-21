"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
const path="/account/equipment/maintenance";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(asset:string,status:string):never{redirect(path+"?status="+status+"&asset="+asset);}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),asset=field(f,"asset");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(!isUuid(asset))redirect("/account/equipment");
 if(selected.id!==field(f,"organization"))finish(asset,"selection");
 return {supabase,org:selected.id,asset};
}
export async function openMaintenance(f:FormData){
 const {supabase,org,asset}=await manager(f),request=field(f,"request"),kind=field(f,"kind");
 if(!isUuid(request)||!["preventive","corrective"].includes(kind))finish(asset,"invalid");
 const {error}=await supabase.rpc("open_equipment_maintenance",{p_org:org,p_asset:asset,p_request:request,p_kind:kind});
 finish(asset,error?.code==="55000"?"unavailable":error?"failed":"opened");
}
export async function completeMaintenance(f:FormData){
 const {supabase,org,asset}=await manager(f),maintenance=field(f,"maintenance"),condition=field(f,"condition");
 if(!isUuid(maintenance)||!["good","worn","damaged"].includes(condition))finish(asset,"invalid");
 const {error}=await supabase.rpc("complete_equipment_maintenance",{p_org:org,p_asset:asset,p_maintenance:maintenance,p_condition:condition});
 finish(asset,error?"failed":"completed");
}
