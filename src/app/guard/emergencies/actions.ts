"use server";
import {revalidatePath} from "next/cache";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validEmergencySimulationInput} from "../../../emergencies.mjs";
export type SimulationState={status:"idle"|"saved"|"invalid"|"forbidden"|"unavailable"|"conflict"|"failed";event?:string};
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function recordSimulation(_previous:SimulationState,f:FormData):Promise<SimulationState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),request=field(f,"request");
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 const scenario=field(f,"scenario"),mode=field(f,"mode"),documentation=field(f,"documentation");
 if(!validEmergencySimulationInput(scenario,mode,documentation)||!isUuid(shift)||!isUuid(request)||field(f,"confirm")!=="yes")return {status:"invalid"};
 const {data,error}=await supabase.rpc("record_emergency_simulated_event",{p_org:selected.id,p_shift:shift,p_request:request,p_scenario:scenario,p_mode:mode,p_documentation_kind:documentation,p_confirm_simulation:true});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(!isUuid(data))return {status:"failed"};
 revalidatePath("/guard/emergencies");
 return {status:"saved",event:data};
}
