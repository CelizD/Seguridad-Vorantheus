"use server";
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
 const {error}=await supabase.rpc("register_vehicle_entry",{p_org:org,p_shift:shift,p_request:request,p_plate:p.plate,p_country:p.country,p_region:p.region,p_confirm:true});
 result(shift,error);
}
export async function registerExit(f:FormData){
 const {supabase,org,shift,request}=await context(f),movement=field(f,"movement");
 if(!isUuid(movement))finish(shift,"invalid");
 const {error}=await supabase.rpc("register_vehicle_exit",{p_org:org,p_shift:shift,p_movement:movement,p_request:request,p_confirm:true});
 result(shift,error);
}
