"use server";
import {revalidatePath} from "next/cache";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {normalizeParcelReceipt} from "../../../parcels.mjs";
export type ReceiptState={status:"idle"|"saved"|"invalid"|"forbidden"|"unavailable"|"conflict"|"failed";receipt?:string};
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function recordReceipt(_previous:ReceiptState,f:FormData):Promise<ReceiptState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),request=field(f,"request");
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 const v=normalizeParcelReceipt(field(f,"kind"),field(f,"condition"),field(f,"destination"),field(f,"document_kind"),field(f,"document_ref"));
 if(!v||!isUuid(shift)||!isUuid(request)||field(f,"confirm")!=="yes")return {status:"invalid"};
 const {data,error}=await supabase.rpc("record_parcel_receipt",{p_org:selected.id,p_shift:shift,p_request:request,p_kind:v.kind,p_condition:v.condition,p_destination:v.destination,p_document_kind:v.documentKind,p_document_ref:v.documentRef,p_confirm:true});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(!isUuid(data))return {status:"failed"};
 revalidatePath("/guard/parcels");
 return {status:"saved",receipt:data};
}
