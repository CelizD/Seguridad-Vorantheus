"use server";
import {redirect} from "next/navigation";
import {loadContext} from "../../../lib/context";
import {isUuid} from "../../../identity.mjs";
import {canWriteLogbook,validLogbookContent} from "../../../logbook.mjs";
const field=(f:FormData,k:string)=>{const v=f.get(k);return typeof v==="string"?v:"";};
export async function appendLogbook(f:FormData){
 const {selected,supabase}=await loadContext();
 if(!selected||!canWriteLogbook(selected.role))redirect("/account?status=forbidden");
 if(field(f,"organization")!==selected.id)redirect("/guard/logbook?status=selection");
 const shift=field(f,"shift"),request=field(f,"request"),category=field(f,"category"),body=field(f,"body").trim();
 if(!isUuid(shift)||!isUuid(request)||!validLogbookContent(category,body))redirect("/guard/logbook?status=invalid");
 const {error}=await supabase.rpc("append_logbook_entry",{p_org:selected.id,p_shift:shift,p_request:request,p_category:category,p_body:body});
 redirect("/guard/logbook?status="+(!error?"saved":error.code==="55000"?"closed":error.code==="22023"?"invalid":"failed"));
}
