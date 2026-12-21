"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageRules,normalizeRule,validSimulationReceipt,validReviewDecision} from "../../../automation.mjs";
import type {EvaluationState} from "../../../automation.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/automation?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function manager(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageRules(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function createRule(f:FormData){
 const {supabase,org,site}=await manager(f),request=field(f,"request"),v=normalizeRule(field(f,"code"),field(f,"event"),field(f,"threshold"),field(f,"action"),field(f,"mode"));
 if(!v||!isUuid(request))finish(site,"invalid");
 const {error}=await supabase.rpc("create_automation_rule",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_event:v.event,p_threshold:v.threshold,p_action:v.action,p_mode:v.mode});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error?"failed":"saved");
}
export async function archiveRule(f:FormData){
 const {supabase,org,site}=await manager(f),id=field(f,"rule");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("archive_automation_rule",{p_org:org,p_site:site,p_rule:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"archived");
}

export async function evaluateRule(_previous:EvaluationState,f:FormData):Promise<EvaluationState>{
 const {supabase,org,site}=await manager(f),id=field(f,"rule"),request=field(f,"request");
 if(!isUuid(id)||!isUuid(request)||field(f,"confirm")!=="yes")return {error:"Confirma la simulación."};
 const {data,error}=await supabase.rpc("evaluate_automation_rule",{p_org:org,p_site:site,p_rule:id,p_request:request});
 if(error?.code==="42501")return {error:"Sin autorización, borrador archivado o módulo de origen deshabilitado."};
 if(error||!Array.isArray(data)||data.length!==1||!validSimulationReceipt(data[0]))return {error:"No se confirmó la simulación. Puedes reintentar la misma solicitud."};
 return {receipt:data[0]};
}

export async function reviewResult(f:FormData){
 const {supabase,org,site}=await manager(f),rule=field(f,"rule"),run=field(f,"run"),request=field(f,"request"),decision=field(f,"decision"),after=field(f,"after");
 if(!isUuid(rule))finish(site,"invalid");
 const result=(status:string):never=>redirect("/account/automation/results?"+new URLSearchParams({site,rule,status,...(isUuid(after)?{after}:{})}));
 if(!isUuid(run)||!isUuid(request)||!validReviewDecision(decision)||field(f,"confirm")!=="yes")result("invalid");
 const {data,error}=await supabase.rpc("review_automation_result",{p_org:org,p_site:site,p_rule:rule,p_run:run,p_request:request,p_decision:decision});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 result(error?.code==="23505"?"conflict":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"reviewed");
}
