"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageGoodsCatalog,normalizeGoodsItem} from "../../../goods.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/goods?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageGoodsCatalog(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function registerGoods(f:FormData){
 const {supabase,org,site}=await manager(f),request=field(f,"request"),v=normalizeGoodsItem(field(f,"code"),field(f,"label"),field(f,"kind"),field(f,"unit"));
 if(!v||!isUuid(request)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("register_goods_item",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_label:v.label,p_kind:v.kind,p_unit:v.unit});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function retireGoods(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"item");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("retire_goods_item",{p_org:org,p_site:site,p_item:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"retired");
}
