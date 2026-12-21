"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../../../lib/context";
import {isUuid} from "../../../../../identity.mjs";
import {parseVisitorInvitation} from "../../../../../visitor-invitations.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export type IssueState={status:"idle"|"issued"|"replayed"|"invalid"|"forbidden"|"unavailable"|"failed"|"conflict";reference?:string};
async function scope(f:FormData){
 const {selected,supabase}=await loadContext(),site=field(f,"site"),preregistration=field(f,"preregistration");
 if(!selected||!["owner","admin"].includes(selected.role)||selected.id!==field(f,"organization")||!isUuid(site)||!isUuid(preregistration))return null;
 return {supabase,org:selected.id,site,preregistration};
}
export async function issueInvitation(_previous:IssueState,f:FormData):Promise<IssueState>{
 const ctx=await scope(f);if(!ctx)return {status:"forbidden"};
 const request=field(f,"request");if(!isUuid(request))return {status:"invalid"};
 const {data,error}=await ctx.supabase.rpc("issue_visitor_invitation",{p_org:ctx.org,p_site:ctx.site,p_preregistration:ctx.preregistration,p_request:request});
 if(error)return {status:error.code==="42501"?"forbidden":error.code==="55000"?"unavailable":error.code==="23505"?"conflict":error.code==="22023"?"invalid":"failed"};
 if(!data||!isUuid(data.invitation_id))return {status:"failed"};
 if(data.reference===null)return {status:"replayed"};
 const reference=parseVisitorInvitation(data.reference);
 return reference?{status:"issued",reference}:{status:"failed"};
}
export async function revokeInvitation(f:FormData){
 const ctx=await scope(f);if(!ctx)redirect("/account?status=forbidden");
 const invitation=field(f,"invitation");
 const base="/account/visitors/preregistration/invitations?"+new URLSearchParams({site:ctx.site,id:ctx.preregistration});
 if(!isUuid(invitation)||field(f,"confirm")!=="yes")redirect(base+"&status=invalid");
 const {error}=await ctx.supabase.rpc("revoke_visitor_invitation",{p_org:ctx.org,p_site:ctx.site,p_preregistration:ctx.preregistration,p_invitation:invitation});
 if(error?.code==="42501")redirect("/account?status=forbidden");
 redirect(base+"&status="+(error?"failed":"revoked"));
}
