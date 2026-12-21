"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageGoodsCatalog,normalizeGoodsAuthorization} from "../../../../goods.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/goods/authorizations?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageGoodsCatalog(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function createAuthorization(f:FormData){
 const {supabase,org,site}=await manager(f),post=field(f,"post"),request=field(f,"request"),v=normalizeGoodsAuthorization(field(f,"code"),field(f,"direction"),field(f,"quantity"),field(f,"document_kind"),field(f,"document_ref"),field(f,"minutes"));
 if(!v||!isUuid(post)||!isUuid(request)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("create_goods_authorization",{p_org:org,p_site:site,p_post:post,p_request:request,p_code:v.code,p_direction:v.direction,p_quantity:v.quantity,p_document_kind:v.documentKind,p_document_ref:v.documentRef,p_minutes:v.minutes});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"conflict":error?.code==="22023"?"invalid":error?.code==="55000"?"unavailable":error||!isUuid(data)?"failed":"saved");
}
export async function revokeAuthorization(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"authorization");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("revoke_goods_authorization",{p_org:org,p_site:site,p_authorization:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="55000"?"unavailable":error?"failed":"revoked");
}
