"use server";
import { redirect } from "next/navigation";
import { loadContext } from "../../../lib/context";
import { isUuid } from "../../../identity.mjs";
import { canManagePatrols,canViewPatrols,normalizePointCode,validPatrolName,validPointInstructions,validPointLocation,validOrderedPoints,parsePointQr } from "../../../patrol.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/patrols?status="+status+(isUuid(site)?"&site="+site:""));}
async function manager(f:FormData){
 const {supabase,selected}=await loadContext(),site=field(f,"site");
 if(!selected||!canManagePatrols(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)finish(site,"selection");
 if(!isUuid(site))finish("","invalid");
 return {supabase,org:selected.id,site};
}
const errStatus=(error:{code?:string}|null)=>!error?"saved":error.code==="23505"?"duplicate":error.code==="40001"?"stale":error.code==="55000"?"dependent":error.code==="54000"?"limit":"failed";
function int(value:string){return /^\d{1,9}$/.test(value)?Number(value):null;}
export async function savePoint(f:FormData){
 const {supabase,org,site}=await manager(f),point=field(f,"point"),expected=field(f,"revision"),code=normalizePointCode(field(f,"code")),name=field(f,"name").trim(),instructions=field(f,"instructions").trim();
 const raw=[field(f,"latitude"),field(f,"longitude"),field(f,"radius")],lat=raw[0].trim()?Number(raw[0]):null,lon=raw[1].trim()?Number(raw[1]):null,radius=raw[2].trim()?int(raw[2]):null;
 if((point&&(!isUuid(point)||!int(expected)))||(!point&&expected)||!code||!validPatrolName(name)||!validPointInstructions(instructions)||!validPointLocation(lat,lon,radius)||Boolean(raw[2].trim()&&radius===null))finish(site,"invalid");
 const {error}=await supabase.rpc("save_patrol_point",{p_org:org,p_site:site,p_point:point||null,p_expected:expected?int(expected):null,p_code:code,p_name:name,p_instructions:instructions,p_lat:lat,p_lon:lon,p_radius:radius});
 finish(site,errStatus(error));
}
export async function changePoint(f:FormData){
 const {supabase,org,site}=await manager(f),point=field(f,"point"),revision=int(field(f,"revision")),action=field(f,"action");
 if(!isUuid(point)||!revision||!["activate","deactivate","rotate"].includes(action))finish(site,"invalid");
 if(action==="rotate"&&field(f,"confirm")!=="yes")finish(site,"invalid");
 const args={p_org:org,p_site:site,p_point:point,p_expected:revision};
 const {error}=action==="rotate"?await supabase.rpc("rotate_patrol_point_code",args):await supabase.rpc("set_patrol_point_active",{...args,p_active:action==="activate"});
 finish(site,error?errStatus(error):action==="rotate"?"rotated":"saved");
}
export async function saveRoute(f:FormData){
 const {supabase,org,site}=await manager(f),post=field(f,"post"),route=field(f,"route"),expected=field(f,"expected"),name=field(f,"name").trim(),interval=int(field(f,"interval")),points=f.getAll("point");
 if(!isUuid(post)||(route?(!isUuid(route)||!isUuid(expected)):Boolean(expected))||!validPatrolName(name)||interval===null||interval<15||interval>480||!validOrderedPoints(points))finish(site,"invalid");
 const {error}=await supabase.rpc("save_patrol_route",{p_org:org,p_site:site,p_post:post,p_route:route||null,p_expected:expected||null,p_name:name,p_interval:interval,p_points:points});
 finish(site,errStatus(error));
}
export async function toggleRoute(f:FormData){
 const {supabase,org,site}=await manager(f),route=field(f,"route"),expected=field(f,"expected"),enabled=field(f,"enabled");
 if(!isUuid(route)||!isUuid(expected)||!["true","false"].includes(enabled))finish(site,"invalid");
 const {error}=await supabase.rpc("set_patrol_route_enabled",{p_org:org,p_site:site,p_route:route,p_expected:expected,p_enabled:enabled==="true"});
 finish(site,errStatus(error));
}
export type CheckResult={status:string;name?:string;pointCode?:string;site?:string};
export async function verifyPoint(_previous:CheckResult,f:FormData):Promise<CheckResult>{
 const {supabase,selected}=await loadContext(),code=parsePointQr(field(f,"code"));
 if(!selected||!canViewPatrols(selected.role)||selected.id!==field(f,"organization"))return {status:"forbidden"};
 if(!code)return {status:"invalid"};
 const {data,error}=await supabase.rpc("check_patrol_point_code",{p_org:selected.id,p_code:code});
 if(error)return {status:"failed"};
 const row=data?.[0];return row?{status:row.status,name:row.name,pointCode:row.point_code,site:row.site_name}:{status:"invalid"};
}
