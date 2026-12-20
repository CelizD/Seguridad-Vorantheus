"use server";
import { randomUUID } from "node:crypto";
import { redirect } from "next/navigation";
import { loadContext } from "../../../lib/context";
import { isUuid } from "../../../identity.mjs";
import { canManagePersonnel,canVerifyPersonnel,normalizeEmployeeNumber,validPersonnelName,parseCredential } from "../../../personnel.mjs";
import { MAX_PHOTO_BYTES,normalizePersonnelPhoto } from "../../../personnel-image.mjs";
const path="/account/personnel";
const value=(form:FormData,key:string)=>{const v=form.get(key);return typeof v==="string"?v:"";};
function finish(status:string):never{redirect(path+"?status="+status);}
async function manager(form:FormData){
  const {supabase,selected}=await loadContext();
  if(!selected||!canManagePersonnel(selected.role))redirect("/account?status=forbidden");
  if(value(form,"organization")!==selected.id)finish("selection");
  const user=value(form,"user");
  if(!isUuid(user))finish("invalid");
  return {supabase,args:{p_org:selected.id,p_user:user}};
}
export async function saveProfile(form:FormData){
  const {supabase,args}=await manager(form);
  const name=value(form,"name").trim(),number=normalizeEmployeeNumber(value(form,"number"));
  if(!number||!validPersonnelName(name))finish("invalid");
  const {error}=await supabase.rpc("upsert_personnel_profile",{...args,p_number:number,p_name:name});
  finish(error?.code==="23505"?"duplicate":error?"failed":"saved");
}
export async function setPost(form:FormData){
  const {supabase,args}=await manager(form);
  const post=value(form,"post"),enabled=value(form,"enabled");
  if(!isUuid(post)||!["true","false"].includes(enabled))finish("invalid");
  const {error}=await supabase.rpc("set_personnel_post",{...args,p_post:post,p_enabled:enabled==="true"});
  finish(error?"failed":"saved");
}
export async function issueCard(form:FormData){
  const {supabase,args}=await manager(form);
  const days=Number(value(form,"days"));
  if(!Number.isInteger(days)||days<1||days>365)finish("invalid");
  const {error}=await supabase.rpc("issue_personnel_credential",{...args,p_days:days});
  finish(error?"failed":"saved");
}
export async function revokeCard(form:FormData){
  const {supabase,args}=await manager(form);
  const {error}=await supabase.rpc("revoke_personnel_credential",args);
  finish(error?"failed":"saved");
}
export async function savePhoto(form:FormData){
  const {supabase,args}=await manager(form);
  const file=form.get("photo"),remove=value(form,"remove")==="true";
  const {data:old,error:readError}=await supabase.rpc("get_personnel_photo",args);
  if(readError)finish("failed");
  const bucket=supabase.storage.from("personnel-photos");
  let next:string|null=null;
  if(!remove){
    if(!(file instanceof File)||file.size<1||file.size>MAX_PHOTO_BYTES||!["image/jpeg","image/png"].includes(file.type))finish("photo");
    let bytes:Buffer;
    try{bytes=await normalizePersonnelPhoto(new Uint8Array(await file.arrayBuffer()));}catch{finish("photo");}
    next=args.p_org+"/"+args.p_user+"/"+randomUUID()+".jpg";
    const {error}=await bucket.upload(next,bytes,{contentType:"image/jpeg",upsert:false,cacheControl:"0"});
    if(error)finish("failed");
  }
  const {data,error}=await supabase.rpc("set_personnel_photo",{...args,p_expected:old??null,p_path:next});
  if(error||data!==true){if(next)await bucket.remove([next]);finish("failed");}
  if(old&&old!==next){const {error:cleanupError}=await bucket.remove([old]);if(cleanupError)finish("cleanup");}
  finish("saved");
}
export type Verification={status:string;name?:string;number?:string;role?:string;expires?:string};
export async function verifyCard(_previous:Verification,form:FormData):Promise<Verification>{
  const {supabase,selected}=await loadContext();
  if(!selected||!canVerifyPersonnel(selected.role)||value(form,"organization")!==selected.id)return {status:"forbidden"};
  const code=parseCredential(value(form,"code"));
  if(!code)return {status:"invalid"};
  const {data,error}=await supabase.rpc("verify_personnel_credential",{p_org:selected.id,p_code:code});
  if(error)return {status:"failed"};
  const card=data?.[0];
  return card?{status:card.credential_status,name:card.display_name??undefined,number:card.employee_number??undefined,role:card.role??undefined,expires:card.expires_at??undefined}:{status:"invalid"};
}
