"use server";
import {revalidatePath} from "next/cache";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {normalizeGoodsMovement} from "../../../goods.mjs";
export type GoodsMovementState={status:"idle"|"saved"|"invalid"|"forbidden"|"unavailable"|"conflict"|"failed";receipt?:string};
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function recordMovement(_previous:GoodsMovementState,f:FormData):Promise<GoodsMovementState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),request=field(f,"request");
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 const v=normalizeGoodsMovement(field(f,"code"),field(f,"direction"),field(f,"quantity"),field(f,"document_kind"),field(f,"document_ref"));
 if(!v||!isUuid(shift)||!isUuid(request)||field(f,"confirm")!=="yes")return {status:"invalid"};
 const {data,error}=await supabase.rpc("record_goods_movement",{p_org:selected.id,p_shift:shift,p_request:request,p_code:v.code,p_direction:v.direction,p_quantity:v.quantity,p_document_kind:v.documentKind,p_document_ref:v.documentRef,p_confirm:true});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(!isUuid(data))return {status:"failed"};
 revalidatePath("/guard/goods");
 return {status:"saved",receipt:data};
}
