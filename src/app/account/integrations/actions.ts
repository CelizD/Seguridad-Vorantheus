"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canManageIntegrationDrafts,normalizeIntegrationDraft,validPlantRef,validAssetRef,normalizeLocalAssetCode,buildReconciliationBatch,validReconciliationReceipt} from "../../../integrations.mjs";
import type {ReconciliationState} from "../../../integrations.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,status:string):never{redirect("/account/integrations?"+new URLSearchParams({status,...(isUuid(site)?{site}:{})}));}
async function owner(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site");
 if(!selected||!canManageIntegrationDrafts(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization")||!isUuid(site))finish(site,"invalid");
 return {supabase,org:selected.id,site};
}
export async function createDraft(f:FormData){
 const {supabase,org,site}=await owner(f),request=field(f,"request"),v=normalizeIntegrationDraft(field(f,"code"),field(f,"provider"),field(f,"purpose"),field(f,"mode"));
 if(!v||!isUuid(request)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {data,error}=await supabase.rpc("create_integration_draft",{p_org:org,p_site:site,p_request:request,p_code:v.code,p_provider:v.provider,p_purpose:v.purpose,p_mode:v.mode});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function archiveDraft(f:FormData){
 const {supabase,org,site}=await owner(f),id=field(f,"draft");
 if(!isUuid(id)||field(f,"confirm")!=="yes")finish(site,"invalid");
 const {error}=await supabase.rpc("archive_integration_draft",{p_org:org,p_site:site,p_draft:id});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,error?"failed":"archived");
}

async function mappingContext(f:FormData){
 const {supabase,org,site}=await owner(f),draft=field(f,"draft"),request=field(f,"request");
 if(!isUuid(draft))finish(site,"invalid");
 const result=(status:string):never=>redirect("/account/integrations/mappings?"+new URLSearchParams({site,draft,status}));
 if(!isUuid(request)||field(f,"version")!=="1"||field(f,"confirm")!=="yes")result("invalid");
 return {supabase,org,site,draft,request,result};
}
export async function createSiteMapping(f:FormData){
 const {supabase,org,site,draft,request,result}=await mappingContext(f),plant=field(f,"plant");
 if(!validPlantRef(plant))result("invalid");
 const {data,error}=await supabase.rpc("create_integration_site_mapping",{p_org:org,p_site:site,p_draft:draft,p_request:request,p_plant:plant,p_version:1});
 result(error?.code==="42501"?"forbidden":error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error||!isUuid(data)?"failed":"saved");
}
export async function createAssetMapping(f:FormData){
 const {supabase,org,site,draft,request,result}=await mappingContext(f),code=normalizeLocalAssetCode(field(f,"asset_code")),ref=field(f,"asset_ref");
 if(!code||!validAssetRef(ref))result("invalid");
 const {data,error}=await supabase.rpc("create_integration_asset_mapping",{p_org:org,p_site:site,p_draft:draft,p_request:request,p_asset_code:code,p_asset_ref:ref,p_version:1});
 result(error?.code==="42501"?"forbidden":error?.code==="23505"?"duplicate":error?.code==="22023"?"invalid":error?.code==="55000"?"plant":error||!isUuid(data)?"failed":"saved");
}

export async function reconcileDraft(_previous:ReconciliationState,f:FormData):Promise<ReconciliationState>{
 const {supabase,org,site}=await owner(f),draft=field(f,"draft"),request=field(f,"request"),items=buildReconciliationBatch(field(f,"plant"),field(f,"references"));
 if(!isUuid(draft)||!isUuid(request)||field(f,"confirm")!=="yes"||items===null)return {error:"Confirma la prueba y usa hasta 100 referencias ficticias distintas."};
 const {data,error}=await supabase.rpc("reconcile_integration_draft",{p_org:org,p_site:site,p_draft:draft,p_request:request,p_items:items});
 if(error?.code==="42501")return {error:"Sin autorización, borrador archivado o módulo deshabilitado."};
 if(error?.code==="22023")return {error:"El lote no cumple el contrato sintético de la planta."};
 if(error?.code==="23505")return {error:"La solicitud ya se usó con otro lote. Prepara una nueva prueba."};
 if(error||!validReconciliationReceipt(data))return {error:"No se confirmó la prueba. Reintenta el mismo lote y solicitud."};
 return {receipt:data};
}
