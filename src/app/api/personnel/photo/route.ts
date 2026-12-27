import { authConfig } from "../../../../lib/config";
import { loadContext } from "../../../../lib/context";
import { isUuid } from "../../../../identity.mjs";
import { canManagePersonnel,isPersonnelRole } from "../../../../personnel.mjs";
export const dynamic="force-dynamic";
const headers={"Cache-Control":"private, no-store, max-age=0","X-Content-Type-Options":"nosniff","Referrer-Policy":"no-referrer","Cross-Origin-Resource-Policy":"same-origin"};
const fail=(status:number)=>new Response(null,{status,headers});
export async function GET(request:Request){
  if(request.headers.get("sec-fetch-site")==="cross-site")return fail(403);
  if(!authConfig())return fail(503);
  const {supabase,user,selected}=await loadContext();
  const params=new URL(request.url).searchParams,org=params.get("org"),target=params.get("user");
  if([...params.keys()].length!==2||params.getAll("org").length!==1||params.getAll("user").length!==1)return fail(404);
  if(!org||!target||!isUuid(org)||!isUuid(target)||selected?.id!==org)return fail(404);
  if(!canManagePersonnel(selected.role)&&!(target===user.id&&isPersonnelRole(selected.role)))return fail(404);
  const {data:path,error}=await supabase.rpc("get_personnel_photo",{p_org:org,p_user:target});
  if(error||!path)return fail(404);
  const {data:photo,error:downloadError}=await supabase.storage.from("personnel-photos").download(path);
  if(downloadError||!photo||photo.size>524288)return fail(404);
  return new Response(await photo.arrayBuffer(),{headers:{...headers,"Content-Type":"image/jpeg"}});
}
