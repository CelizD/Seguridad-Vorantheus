"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageParcelPoints,validParcelAuthorizationMinutes} from "../../../../parcels.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/parcels/custody?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageParcelPoints(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function authorizeDelivery(f:FormData){
 const {supabase,org,site}=await manager(f),receipt=field(f,"receipt"),request=field(f,"request"),minutes=field(f,"minutes");
 if(!isUuid(receipt)||!isUuid(request)||!validParcelAuthorizationMinutes(minutes)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("create_parcel_delivery_authorization",{p_org:org,p_site:site,p_receipt:receipt,p_request:request,p_minutes:Number(minutes)});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"conflict":error?.code==="55000"?"unavailable":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function revokeDelivery(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"authorization");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("revoke_parcel_delivery_authorization",{p_org:org,p_site:site,p_authorization:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="55000"?"unavailable":error?"failed":"revoked");
}
