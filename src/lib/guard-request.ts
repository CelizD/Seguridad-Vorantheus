import type { NextRequest } from "next/server";
export async function readSmallJSON(request:NextRequest):Promise<unknown>{
  const length=request.headers.get("content-length");
  if(length!==null&&(!/^\d+$/.test(length)||Number(length)>2048))throw new Error("Oversized request");
  if(!request.body)throw new Error("Missing body");
  const reader=request.body.getReader();let size=0,text="";
  const decoder=new TextDecoder("utf-8",{fatal:true});
  try{
    for(;;){const {value,done}=await reader.read();if(done)break;size+=value.byteLength;
      if(size>2048){await reader.cancel();throw new Error("Oversized request");}
      text+=decoder.decode(value,{stream:true});
    }
    return JSON.parse(text+decoder.decode());
  }finally{reader.releaseLock();}
}
export function hasTrustedOrigin(request:NextRequest){
  const raw=request.headers.get("origin");
  if(!raw)return false;
  try{
    const origin=new URL(raw);
    if(origin.origin!==raw||origin.username||origin.password)return false;
    const local=["localhost","127.0.0.1","[::1]"].includes(origin.hostname);
    if(origin.protocol!=="https:"&&!(local&&origin.protocol==="http:"))return false;
    // Explicit public origin for reverse proxies that rewrite Host; otherwise require the actual Host.
    const configured=process.env.GUARD_APP_ORIGIN;
    return configured?origin.origin===configured:origin.host===request.headers.get("host")?.toLowerCase();
  }catch{return false;}
}
