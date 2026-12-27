import "server-only";
import {cookies} from "next/headers";
import {serverSupabase} from "./supabase";
import {authConfig,selectedOrganizationCookie} from "./config";
import {validEvidenceKey} from "../patrol-evidence.mjs";
import {isUuid} from "../identity.mjs";
export const privateHeaders={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache","X-Content-Type-Options":"nosniff","Referrer-Policy":"no-referrer","Cross-Origin-Resource-Policy":"same-origin"};
export function evidenceError(status:number,reason:string){return Response.json({ok:false,reason},{status,headers:privateHeaders});}
export async function evidenceContext(org:string){
 if(!authConfig())return {ok:false as const,status:503,reason:"config"};
 if(!isUuid(org)||org!==org.toLowerCase()||(await cookies()).get(selectedOrganizationCookie)?.value?.toLowerCase()!==org)return {ok:false as const,status:403,reason:"scope"};
 const supabase=await serverSupabase(),{data:{user},error}=await supabase.auth.getUser();
 if(error||!user||!user.email_confirmed_at||!user.email)return {ok:false as const,status:401,reason:"session"};
 return {ok:true as const,supabase,actor:user.id.toLowerCase()};
}
export function evidenceKey(){const key=process.env.PATROL_EVIDENCE_SERVER_KEY;return validEvidenceKey(key)?key:null;}
export function rpcEvidenceError(error:{code?:string}){
 return evidenceError(error.code==="42501"?403:error.code==="22023"?400:["40001","55000","23505"].includes(error.code??"")?409:503,error.code==="42501"?"scope":error.code==="40001"?"stale":error.code==="55000"?"state":error.code==="23505"?"stale":error.code==="22023"?"invalid":"unavailable");
}
export async function readBoundedBytes(request:Request,max:number){
 const len=request.headers.get("content-length");
 if(len!==null&&(!/^\d+$/.test(len)||Number(len)>max))throw Error("Oversized input");
 if(!request.body)throw Error("No body");
 const reader=request.body.getReader(),chunks:Uint8Array[]=[];let size=0;
 try{for(;;){const {value,done}=await reader.read();if(done)break;size+=value.byteLength;if(size>max){await reader.cancel();throw Error("Oversized input");}chunks.push(value);}}
 finally{reader.releaseLock();}
 return Buffer.concat(chunks,size);
}
