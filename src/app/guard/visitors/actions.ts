"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validVisitor} from "../../../visitors.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
async function context(f:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/guard/visitors?status=selection");
 const shift=field(f,"shift"),request=field(f,"request");
 if(!isUuid(shift)||!isUuid(request))redirect("/guard/visitors?status=invalid");
 return {supabase,org:selected.id,shift,request};
}
function finish(shift:string,error:{code?:string}|null):never{
 redirect("/guard/visitors?"+new URLSearchParams({shift,status:!error?"saved":error.code==="55000"?"closed":error.code==="22023"?"invalid":"failed"}));
}
export async function registerEntry(f:FormData){
 const {supabase,org,shift,request}=await context(f),name=field(f,"name").trim(),purpose=field(f,"purpose");
 if(!validVisitor(name,purpose))finish(shift,{code:"22023"});
 const {error}=await supabase.rpc("register_visitor_entry",{p_org:org,p_shift:shift,p_request:request,p_name:name,p_purpose:purpose});
 finish(shift,error);
}
export async function registerExit(f:FormData){
 const {supabase,org,shift,request}=await context(f),visit=field(f,"visit");
 if(!isUuid(visit)||field(f,"confirm")!=="yes")finish(shift,{code:"22023"});
 const {error}=await supabase.rpc("register_visitor_exit",{p_org:org,p_shift:shift,p_visit:visit,p_request:request});
 finish(shift,error);
}
