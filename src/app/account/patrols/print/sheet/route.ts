import { redirect } from "next/navigation";
import { authConfig } from "../../../../../lib/config";
import { loadContext } from "../../../../../lib/context";
import { isUuid } from "../../../../../identity.mjs";
import { canManagePatrols,validOrderedPoints,MAX_PRINT_LABELS } from "../../../../../patrol.mjs";
import { labelCsp,renderPatrolLabelSheet,type PrintRow } from "../../../../../patrol-labels.mjs";
export const dynamic="force-dynamic";
const headers={"Cache-Control":"private, no-store, max-age=0","Content-Security-Policy":labelCsp,"Referrer-Policy":"no-referrer","X-Content-Type-Options":"nosniff","X-Frame-Options":"DENY","X-Robots-Tag":"noindex, nofollow","Cross-Origin-Resource-Policy":"same-origin"};
const fail=(status:number,message:string)=>new Response(message,{status,headers:{...headers,"Content-Type":"text/plain; charset=utf-8"}});
export async function GET(request:Request){
 if(request.headers.get("sec-fetch-site")==="cross-site")return fail(403,"Sin permisos para imprimir.");
 if(!authConfig())redirect("/?status=config");
 const {supabase,selected}=await loadContext();
 if(!selected||!canManagePatrols(selected.role))return fail(403,"Sin permisos para imprimir.");
 const params=new URL(request.url).searchParams,sites=params.getAll("site"),points=params.getAll("point");
 if(sites.length!==1||!isUuid(sites[0])||!validOrderedPoints(points,MAX_PRINT_LABELS))return fail(400,"Selecciona entre 1 y 100 puntos de una instalación.");
 const {data,error}=await supabase.rpc("patrol_print_codes",{p_org:selected.id,p_site:sites[0],p_points:points});
 if(error)return fail(error.code==="42501"?403:409,"No se pueden imprimir los puntos. Regresa y selecciona etiquetas vigentes de la empresa.");
 const rows:PrintRow[]=data??[];
 if(rows.length!==points.length||rows.some((r,i)=>r.point_id!==points[i]))return fail(409,"La selección cambió. Vuelve a consultarla.");
 try{return new Response(await renderPatrolLabelSheet(rows,sites[0]),{headers:{...headers,"Content-Type":"text/html; charset=utf-8"}});}
 catch{return fail(500,"No se pudieron preparar las etiquetas.");}
}
