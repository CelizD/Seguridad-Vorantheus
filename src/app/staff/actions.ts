"use server";
import { redirect } from "next/navigation";
import { requireStaff } from "../../lib/staff";
import { isEmail,isUuid,normalizeEmail } from "../../identity.mjs";
import { canManageCompanies,canManageStaff,isEntityName,isPlan,isStaffRole,isStatus } from "../../administration.mjs";
function input(form:FormData,name:string){const value=form.get(name);return typeof value==="string"?value:"";}
export async function provisionCompany(form:FormData) {
  const {supabase,role}=await requireStaff();
  if(!canManageCompanies(role))redirect("/staff?status=forbidden");
  const approval=input(form,"approval").trim(),name=input(form,"name").trim(),email=normalizeEmail(input(form,"email"));
  if(!isUuid(approval)||!isEntityName(name)||!isEmail(email)||input(form,"approved")!=="on")redirect("/staff?status=invalid");
  const {data,error}=await supabase.rpc("staff_provision_organization",{p_approval_id:approval,p_name:name,p_owner_email:email});
  redirect(error||!isUuid(data)?"/staff?status=failed":"/staff?status=provisioned");
}
export async function setCompanyState(form:FormData){
  const {supabase,role}=await requireStaff();
  if(!canManageCompanies(role))redirect("/staff?status=forbidden");
  const org=input(form,"organization"),status=input(form,"status"),plan=input(form,"plan");
  if(!isUuid(org)||!isStatus(status)||!isPlan(plan))redirect("/staff?status=invalid");
  const {data,error}=await supabase.rpc("staff_set_organization",{p_org:org,p_status:status,p_plan:plan});
  redirect(error||!data?"/staff?status=failed":"/staff?status=updated");
}
export async function setStaffMember(form:FormData) {
  const {supabase,role,user}=await requireStaff();
  if(!canManageStaff(role))redirect("/staff?status=forbidden");
  const email=normalizeEmail(input(form,"email")),targetRole=input(form,"role"),status=input(form,"status");
  if(!isEmail(email)||email===normalizeEmail(user.email)||!isStaffRole(targetRole)||!isStatus(status))redirect("/staff?status=invalid");
  const {data,error}=await supabase.rpc("staff_set_member",{p_email:email,p_role:targetRole,p_status:status});
  redirect(error||!isUuid(data)?"/staff?status=failed":"/staff?status=staff-updated");
}
