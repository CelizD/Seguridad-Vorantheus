"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../lib/context";
import {isUuid,isEmail,normalizeEmail} from "../../../../identity.mjs";
function field(form:FormData,k:string){const v=form.get(k);return typeof v==="string"?v:"";}
async function context(form:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||selected.role!=="owner"||field(form,"org")!==selected.id)redirect("/account?status=forbidden");
 const client=field(form,"client");if(!isUuid(client))redirect("/account/admin/client-access?status=invalid");
 return {supabase,org:selected.id,client};
}
function result(client:string,status:string){redirect("/account/admin/client-access?"+new URLSearchParams({client,status}));}
export async function grantAccess(form:FormData){
 const {supabase,org,client}=await context(form),email=normalizeEmail(field(form,"email"));
 if(!isEmail(email)||email.length>254||field(form,"confirmed")!=="on")result(client,"invalid");
 const r=await supabase.rpc("grant_client_portal",{p_org:org,p_client:client,p_email:email});
 result(client,!r.error&&isUuid(r.data)?"saved":"failed");
}
export async function revokeAccess(form:FormData){
 const {supabase,org,client}=await context(form),id=field(form,"grant");
 if(!isUuid(id))result(client,"invalid");
 const r=await supabase.rpc("revoke_client_portal",{p_org:org,p_client:client,p_grant:id});
 result(client,!r.error&&r.data===true?"saved":"failed");
}
