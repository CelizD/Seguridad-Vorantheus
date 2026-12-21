"use server";
import {randomUUID} from "node:crypto";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {normalizeVehiclePlate} from "../../../vehicles.mjs";
const path="/guard/vehicles",field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(shift:string,status:string):never{redirect(path+"?"+new URLSearchParams({status,...(isUuid(shift)?{shift}:{})}));}
async function context(f:FormData){
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),request=field(f,"request");
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(shift,"selection");
 if(!isUuid(shift)||!isUuid(request)||field(f,"confirm")!=="yes")finish(shift,"invalid");
 return {supabase,org:selected.id,shift,request};
}
function result(shift:string,error:{code?:string}|null):never{
 finish(shift,!error?"saved":error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="22023"||error.code==="23505"?"invalid":"failed");
}
export async function registerEntry(f:FormData){
 const {supabase,org,shift,request}=await context(f);
 const p=normalizeVehiclePlate(field(f,"plate"),field(f,"country"),field(f,"region"));
 if(!p)finish(shift,"invalid");
 const visit=field(f,"visit");if(visit&&!isUuid(visit))finish(shift,"invalid");
 const {error}=await supabase.rpc("register_vehicle_entry_linked",{p_org:org,p_shift:shift,p_request:request,p_plate:p.plate,p_country:p.country,p_region:p.region,p_confirm:true,p_visit:visit||null});
 result(shift,error);
}
export async function registerExit(f:FormData){
 const {supabase,org,shift,request}=await context(f),movement=field(f,"movement");
 if(!isUuid(movement))finish(shift,"invalid");
 const {error}=await supabase.rpc("register_vehicle_exit",{p_org:org,p_shift:shift,p_movement:movement,p_request:request,p_confirm:true});
 result(shift,error);
}

export type AccessState={status:"idle"|"eligible"|"visitor_required"|"unavailable"|"invalid"|"forbidden"|"failed";plate?:string;country?:string;region?:string;visit?:string;type?:string;usage?:string;request?:string};
export async function validateAccess(_previous:AccessState,f:FormData):Promise<AccessState>{
 const {selected,supabase}=await loadContext(),shift=field(f,"shift"),visit=field(f,"visit"),p=normalizeVehiclePlate(field(f,"plate"),field(f,"country"),field(f,"region"));
 if(!selected||!canWriteLogbook(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 if(!p||!isUuid(shift)||(visit&&!isUuid(visit)))return {status:"invalid"};
 const {data,error}=await supabase.rpc("validate_vehicle_access",{p_org:selected.id,p_shift:shift,p_plate:p.plate,p_country:p.country,p_region:p.region,p_visit:visit||null});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="22023"?"invalid":"failed"};
 if(data?.status==="visitor_required"||data?.status==="unavailable")return {status:data.status};
 if(data?.status!=="eligible"||typeof data.vehicle_type!=="string"||typeof data.usage_type!=="string")return {status:"failed"};
 return {status:"eligible",...p,visit,type:data.vehicle_type,usage:data.usage_type,request:randomUUID()};
}
