"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
const path="/account/equipment";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect(path+"?status="+status+(isUuid(site)?"&site="+site:""));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,"selection");
 if(!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function registerEquipment(f:FormData){
 const {supabase,org,site}=await manager(f);
 const code=field(f,"code").trim().toUpperCase(),name=field(f,"name").trim(),category=field(f,"category");
 if(!/^[A-Z0-9-]{1,32}$/.test(code)||name.length<1||name.length>120||!["radio","flashlight","phone","uniform","protective","other"].includes(category))finish(site,"invalid");
 const {error}=await supabase.rpc("register_equipment",{p_org:org,p_site:site,p_code:code,p_name:name,p_category:category});
 finish(site,error?.code==="23505"?"duplicate":error?"failed":"saved");
}
export async function retireEquipment(f:FormData){
 const {supabase,org,site}=await manager(f),asset=field(f,"asset");
 if(!isUuid(asset)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("retire_equipment",{p_org:org,p_asset:asset});
 finish(site,error?.code==="55000"?"custody":error?"failed":"retired");
}
