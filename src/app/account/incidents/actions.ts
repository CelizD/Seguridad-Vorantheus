"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canViewTeamLogbook} from "../../../logbook.mjs";
import {validIncidentTransition} from "../../../incidents.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function updateIncident(f:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||!canViewTeamLogbook(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/account/incidents?status=selection");
 const incident=field(f,"incident"),site=field(f,"site"),request=field(f,"request"),expected=field(f,"expected"),next=field(f,"next"),note=field(f,"note").trim();
 if(!isUuid(incident)||!isUuid(site)||!isUuid(request)||!validIncidentTransition(expected,next,note))redirect("/account/incidents?status=invalid");
 const {error}=await supabase.rpc("transition_incident",{p_org:selected.id,p_incident:incident,p_request:request,p_expected:expected,p_next:next,p_note:note});
 redirect("/account/incidents?"+new URLSearchParams({site,incident,status:!error?"saved":error.code==="40001"?"stale":error.code==="22023"?"invalid":"failed"}));
}
