"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {validFormFields} from "../../../forms.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
function finish(site:string,template:string,status:string):never{
 redirect("/account/forms?status="+status+(isUuid(site)?"&site="+site:"")+(isUuid(template)?"&template="+template:""));
}
async function scope(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),template=field(f,"template");
 if(!selected||!["owner","admin"].includes(selected.role))redirect("/account?status=forbidden");
 if(selected.id!==field(f,"organization"))finish(site,template,"selection");
 if(!isUuid(site))finish(site,template,"invalid");
 return {supabase,org:selected.id,site,template};
}
function definition(f:FormData){
 const name=field(f,"name").trim(),raw=field(f,"fields");let fields:unknown;
 if(!name||Array.from(name).length>120||raw.length>24000)return null;
 try{fields=JSON.parse(raw);}catch{return null;}
 return validFormFields(fields)?{name,fields}:null;
}
function status(code:string|undefined,success:string){return code==="42501"?"forbidden":code==="22023"?"invalid":code==="23505"?"duplicate":code==="55000"?"stale":code?"failed":success;}
function revision(f:FormData){const v=field(f,"revision");return /^\d{1,10}$/.test(v)&&Number(v)<=2147483647?Number(v):null;}
export async function createTemplate(f:FormData){
 const {supabase,org,site}=await scope(f),d=definition(f),code=field(f,"code").trim().toUpperCase();
 if(!d||!/^[A-Z0-9-]{1,32}$/.test(code))finish(site,"","invalid");
 const {data,error}=await supabase.rpc("create_form_template",{p_org:org,p_site:site,p_code:code,p_name:d.name,p_fields:d.fields});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,typeof data==="string"?data:"",status(error?.code,"created"));
}
export async function saveDraft(f:FormData){
 const {supabase,org,site,template}=await scope(f),d=definition(f),rev=revision(f);
 if(!isUuid(template)||!d||rev===null)finish(site,template,"invalid");
 const {error}=await supabase.rpc("save_form_draft",{p_org:org,p_site:site,p_template:template,p_revision:rev,p_name:d.name,p_fields:d.fields});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,template,status(error?.code,"saved"));
}
export async function publishTemplate(f:FormData){
 const {supabase,org,site,template}=await scope(f),rev=revision(f);
 if(!isUuid(template)||rev===null||field(f,"confirm")!=="yes")finish(site,template,"invalid");
 const {error}=await supabase.rpc("publish_form_template",{p_org:org,p_site:site,p_template:template,p_revision:rev});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 finish(site,template,status(error?.code,"published"));
}
