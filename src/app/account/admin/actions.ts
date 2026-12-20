"use server";
import { redirect } from "next/navigation";
import { loadContext } from "../../../lib/context";
import { isUuid,isInviteRole } from "../../../identity.mjs";
import { isOptionalModule } from "../../../access.mjs";
import { canAdministerCompany,isEntityName,isStatus } from "../../../administration.mjs";
function input(form:FormData,name:string){const value=form.get(name);return typeof value==="string"?value:"";}
async function requireCompany(form:FormData,ownerOnly=false){
  const {supabase,selected}=await loadContext();
  if(!selected||!canAdministerCompany(selected.role)||(ownerOnly&&selected.role!=="owner"))
    redirect("/account?status=forbidden");
  if(input(form,"organization")!==selected.id)redirect("/account/admin?status=selection");
  return {supabase,selected};
}
function result(success:boolean){redirect(success?"/account/admin?status=saved":"/account/admin?status=failed");}
export async function saveCompanyName(form:FormData){
  const {supabase,selected}=await requireCompany(form,true);
  const name=input(form,"name").trim();
  if(!isEntityName(name))redirect("/account/admin?status=invalid");
  const {data,error}=await supabase.from("organizations").update({name}).eq("id",selected.id).select("id").maybeSingle();
  result(!error&&Boolean(data));
}
export async function saveModule(form:FormData){
  const {supabase,selected}=await requireCompany(form,true);
  const key=input(form,"module"),value=input(form,"enabled");
  if(!isOptionalModule(key)||!["true","false"].includes(value))redirect("/account/admin?status=invalid");
  const {data,error}=await supabase.from("organization_modules").update({enabled:value==="true"}).eq("organization_id",selected.id).eq("module_key",key).select("module_key").maybeSingle();
  result(!error&&Boolean(data));
}
export async function saveCompanyMember(form:FormData){
  const {supabase,selected}=await requireCompany(form,true);
  const user=input(form,"user"),role=input(form,"role"),status=input(form,"status");
  if(!isUuid(user)||!isInviteRole(role)||!isStatus(status))redirect("/account/admin?status=invalid");
  const {data,error}=await supabase.rpc("update_organization_member",{p_org:selected.id,p_user:user,p_role:role,p_status:status});
  result(!error&&data===true);
}
export async function createStructure(form:FormData){
  const {supabase,selected}=await requireCompany(form);
  const kind=input(form,"kind"),name=input(form,"name").trim(),parent=input(form,"parent");
  if(!isEntityName(name)||!["clients","sites","posts"].includes(kind)||(kind!=="clients"&&!isUuid(parent)))redirect("/account/admin?status=invalid");
  const record:Record<string,string>={organization_id:selected.id,name};
  if(kind==="sites")record.client_id=parent;
  if(kind==="posts")record.site_id=parent;
  const {error}=await supabase.from(kind).insert(record);
  result(!error);
}
export async function renameStructure(form:FormData){
  const {supabase,selected}=await requireCompany(form);
  const kind=input(form,"kind"),name=input(form,"name").trim(),id=input(form,"id");
  if(!isUuid(id)||!isEntityName(name)||!["clients","sites","posts"].includes(kind))redirect("/account/admin?status=invalid");
  const {data,error}=await supabase.from(kind).update({name}).eq("organization_id",selected.id).eq("id",id).select("id").maybeSingle();
  result(!error&&Boolean(data));
}
export async function addAssignment(form:FormData){
  const {supabase,selected}=await requireCompany(form);
  const site=input(form,"site"),user=input(form,"user");
  if(!isUuid(site)||!isUuid(user))redirect("/account/admin?status=invalid");
  const {error}=await supabase.from("site_assignments").insert({organization_id:selected.id,site_id:site,user_id:user});
  result(!error);
}
export async function removeAssignment(form:FormData){
  const {supabase,selected}=await requireCompany(form);
  const site=input(form,"site"),user=input(form,"user");
  if(!isUuid(site)||!isUuid(user))redirect("/account/admin?status=invalid");
  const {data,error}=await supabase.from("site_assignments").delete().eq("organization_id",selected.id).eq("site_id",site).eq("user_id",user).select("site_id").maybeSingle();
  result(!error&&Boolean(data));
}
