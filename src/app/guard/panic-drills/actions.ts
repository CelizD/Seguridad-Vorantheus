"use server";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
export type DrillState={status:"idle"|"recorded"|"invalid"|"forbidden"|"unavailable"|"failed";id?:string;at?:string};
export async function recordDrill(_previous:DrillState,f:FormData):Promise<DrillState>{
 const {selected,supabase}=await loadContext(),shift=f.get("shift"),request=f.get("request");
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==f.get("organization"))return {status:"forbidden"};
 if(typeof shift!=="string"||typeof request!=="string"||!isUuid(shift)||!isUuid(request)||f.get("confirm")!=="simulation")return {status:"invalid"};
 const {data,error}=await supabase.rpc("record_panic_drill",{p_org:selected.id,p_shift:shift,p_request:request,p_mode:"simulation",p_confirm:true});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="22023"?"invalid":"failed"};
 if(data?.mode!=="simulation"||data?.dispatch!=="not_supported"||typeof data.drill_id!=="string"||!isUuid(data.drill_id)||typeof data.recorded_at!=="string"||!Number.isFinite(Date.parse(data.recorded_at)))return {status:"failed"};
 return {status:"recorded",id:data.drill_id,at:data.recorded_at};
}
