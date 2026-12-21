"use server";
import {randomUUID} from "node:crypto";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canWriteLogbook} from "../../../../logbook.mjs";
import {parseVisitorInvitation} from "../../../../visitor-invitations.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export type Result={preregistration_id:string;invitation_id:string;visitor_name:string;purpose:string;starts_at:string;ends_at:string;time_zone:string};
export type LookupState={status:"idle"|"found"|"missing"|"invalid"|"forbidden"|"failed";result?:Result;request?:string};
export async function lookupInvitation(_prev:LookupState,f:FormData):Promise<LookupState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),reference=parseVisitorInvitation(field(f,"reference"));
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 if(!isUuid(shift)||!reference)return {status:"invalid"};
 const {data,error}=await supabase.rpc("resolve_visitor_invitation",{p_org:selected.id,p_shift:shift,p_reference:reference});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="22023"?"invalid":"failed"};
 if(!data)return {status:"missing"};
 if(!isUuid(data.preregistration_id)||!isUuid(data.invitation_id)||typeof data.visitor_name!=="string"||typeof data.purpose!=="string"||typeof data.time_zone!=="string"||!Number.isFinite(Date.parse(data.starts_at))||!Number.isFinite(Date.parse(data.ends_at)))return {status:"failed"};
 return {status:"found",result:data,request:randomUUID()};
}

export type ArrivalState={status:"idle"|"saved"|"missing"|"invalid"|"forbidden"|"failed"};
export async function confirmArrival(_prev:ArrivalState,f:FormData):Promise<ArrivalState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),reference=parseVisitorInvitation(field(f,"reference")),request=field(f,"request");
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 if(!isUuid(shift)||!reference||!isUuid(request)||field(f,"confirm")!=="yes")return {status:"invalid"};
 const {data,error}=await supabase.rpc("confirm_visitor_arrival",{p_org:selected.id,p_shift:shift,p_reference:reference,p_request:request,p_confirm:true});
 if(error)return {status:error.code==="42501"||error.code==="55000"?"forbidden":error.code==="22023"?"invalid":"failed"};
 return {status:isUuid(data)?"saved":"missing"};
}
