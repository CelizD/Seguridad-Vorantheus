"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canHandlePanicDrill,validDrillStatus,validDrillTransition,validDrillFollowup} from "../../../panic-drills.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function transitionDrill(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),drill=field(f,"drill"),request=field(f,"request"),expected=field(f,"expected"),next=field(f,"next"),outcome=field(f,"outcome"),filter=field(f,"filter");
 if(!selected||!canHandlePanicDrill(selected.role)||selected.id!==field(f,"organization"))redirect("/account?status=forbidden");
 const finish=(status?:string):never=>redirect("/account/panic-drills?"+new URLSearchParams({site:isUuid(site)?site:"",state:validDrillStatus(filter)?filter:"all",...(status?{status}:{})}));
 if(!isUuid(site)||!isUuid(drill)||!isUuid(request)||!validDrillTransition(expected,next,outcome)||field(f,"confirm")!=="simulation")finish("invalid");
 const {data,error}=await supabase.rpc("transition_panic_drill",{p_org:selected.id,p_site:site,p_drill:drill,p_request:request,p_expected:expected,p_next:next,p_outcome:outcome||null,p_mode:"simulation",p_confirm:true});
 if(error)finish(error.code==="42501"?"forbidden":error.code==="55000"||error.code==="23505"||error.code==="40001"?"changed":error.code==="22023"?"invalid":"failed");
 if(data?.mode!=="simulation"||data?.dispatch!=="not_supported"||data?.drill_id!==drill||data?.transition!==next||data?.outcome!==(outcome||null)||typeof data.event_id!=="string"||!isUuid(data.event_id))finish("failed");
 finish();
}

export async function followupDrill(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),drill=field(f,"drill"),request=field(f,"request"),stage=field(f,"stage"),target=field(f,"target"),detail=field(f,"detail"),filter=field(f,"filter");
 if(!selected||!canHandlePanicDrill(selected.role)||selected.id!==field(f,"organization"))redirect("/account?status=forbidden");
 const finish=(status?:string):never=>redirect("/account/panic-drills?"+new URLSearchParams({site:isUuid(site)?site:"",state:validDrillStatus(filter)?filter:"all",...(status?{status}:{})}));
 if(!isUuid(site)||!isUuid(drill)||!isUuid(request)||!validDrillFollowup(stage,target,detail)||field(f,"confirm")!=="simulation")finish("invalid");
 const {data,error}=await supabase.rpc("record_panic_drill_followup",{p_org:selected.id,p_site:site,p_drill:drill,p_request:request,p_stage:stage,p_target:target,p_detail:detail,p_mode:"simulation",p_confirm:true});
 if(error)finish(error.code==="42501"?"forbidden":error.code==="55000"||error.code==="23505"||error.code==="40001"?"changed":error.code==="22023"?"invalid":"failed");
 if(data?.mode!=="simulation"||data?.dispatch!=="not_supported"||data?.drill_id!==drill||data?.stage!==stage||data?.target!==target||data?.detail!==detail||typeof data.event_id!=="string"||!isUuid(data.event_id))finish("failed");
 finish();
}
