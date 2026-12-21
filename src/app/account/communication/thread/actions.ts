"use server";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canReadChannels,normalizeMessage} from "../../../../communication.mjs";
export type MessageState={status:"idle"|"stored"|"invalid"|"forbidden"|"conflict"|"failed";id?:string;at?:string};
export async function postMessage(_previous:MessageState,f:FormData):Promise<MessageState>{
 const {selected,supabase}=await loadContext(),site=f.get("site"),channel=f.get("channel"),request=f.get("request"),body=normalizeMessage(f.get("body"));
 if(!selected||!canReadChannels(selected.role)||selected.id!==f.get("organization"))return {status:"forbidden"};
 if(!isUuid(site)||!isUuid(channel)||!isUuid(request)||body===null)return {status:"invalid"};
 const {data,error}=await supabase.rpc("post_communication_message",{p_org:selected.id,p_site:site,p_channel:channel,p_request:request,p_body:body});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(data?.delivery!=="stored"||!isUuid(data.message_id)||typeof data.sent_at!=="string"||!Number.isFinite(Date.parse(data.sent_at)))return {status:"failed"};
 return {status:"stored",id:data.message_id,at:data.sent_at};
}
