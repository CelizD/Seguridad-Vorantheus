"use server";
import {revalidatePath} from "next/cache";
import {loadContext} from "../../../../lib/context";
import {isUuid} from "../../../../identity.mjs";
import {canManageEmergencyPoints,emergencyNextState} from "../../../../emergencies.mjs";
export type CoordinationState={status:"idle"|"saved"|"invalid"|"forbidden"|"stale"|"conflict"|"failed"};
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function advanceSimulation(_previous:CoordinationState,f:FormData):Promise<CoordinationState>{
 const {selected,supabase}=await loadContext(),site=field(f,"site"),event=field(f,"event"),request=field(f,"request"),version=field(f,"version");
 if(!selected||selected.id!==field(f,"organization")||!canManageEmergencyPoints(selected.role))return {status:"forbidden"};
 const next=version==="0"||version==="1"?emergencyNextState(Number(version)):null;
 if(!isUuid(site)||!isUuid(event)||!isUuid(request)||!next||field(f,"state")!==next||field(f,"confirm")!=="yes")return {status:"invalid"};
 const {data,error}=await supabase.rpc("advance_emergency_simulation",{p_org:selected.id,p_site:site,p_event:event,p_request:request,p_expected_version:Number(version),p_state:next,p_confirm_simulation:true});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"stale":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(!isUuid(data))return {status:"failed"};
 revalidatePath("/account/emergencies/coordination");
 return {status:"saved"};
}
