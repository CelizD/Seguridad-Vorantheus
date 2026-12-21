"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {normalizeVehicleInput} from "../../../vehicles.mjs";
const path="/account/vehicles";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect(path+"?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 if(!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function registerVehicle(f:FormData){
 const {supabase,org,site}=await manager(f),request=field(f,"request");
 const v=normalizeVehicleInput(Object.fromEntries(["code","plate","country","region","type","usage"].map(k=>[k,field(f,k)])));
 if(!v||!isUuid(request))finish(site,"invalid");
 const {error}=await supabase.rpc("register_vehicle",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_plate:v.plate,p_country:v.country,p_region:v.region,p_type:v.type,p_usage:v.usage});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error?"failed":"saved");
}
export async function retireVehicle(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"vehicle");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("retire_vehicle",{p_org:org,p_site:site,p_vehicle:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="55000"?"present":error?"failed":"retired");
}
