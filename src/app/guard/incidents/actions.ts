"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook} from "../../../logbook.mjs";
import {validIncident} from "../../../incidents.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function reportIncident(f:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/guard/incidents?status=selection");
 const shift=field(f,"shift"),request=field(f,"request"),category=field(f,"category"),severity=field(f,"severity"),title=field(f,"title").trim(),description=field(f,"description").trim();
 if(!isUuid(shift)||!isUuid(request)||!validIncident(category,severity,title,description))redirect("/guard/incidents?status=invalid");
 const {error}=await supabase.rpc("report_incident",{p_org:selected.id,p_shift:shift,p_request:request,p_category:category,p_severity:severity,p_title:title,p_description:description});
 redirect("/guard/incidents?status="+(!error?"saved":error.code==="55000"?"closed":error.code==="22023"?"invalid":"failed"));
}
