"use client";
import {useRef,useState} from "react";
import {useRouter} from "next/navigation";
import {sha256Pattern} from "../../../patrol-evidence.mjs";
import {EvidenceCapture} from "../patrols/evidence";
import type {PhotoSide} from "./shared";
export function HandoverPhotoCapture({organization,actor,handover,side,configured}:{organization:string;actor:string;handover:string;side:PhotoSide;configured:boolean}){
 const router=useRouter(),last=useRef<{digest:string;redactions:number;id:string}|null>(null),[done,setDone]=useState(false);
 async function save(blob:Blob,redactions:number){
  if(!configured||!navigator.onLine)return false;
  try{
   const digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",await blob.arrayBuffer())),x=>x.toString(16).padStart(2,"0")).join("");
   if(!last.current||last.current.digest!==digest||last.current.redactions!==redactions)last.current={digest,redactions,id:crypto.randomUUID()};
   const id=last.current.id,p=new URLSearchParams({org:organization,handover,side,request:id,redactions:String(redactions)});
   const response=await fetch("/api/guard/handover-photo?"+p,{method:"POST",headers:{"Content-Type":"image/jpeg"},body:blob,credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
   const data=await response.json(),r=data.receipt;
   if(!response.ok||!data.ok||!r||r.organizationId!==organization||r.userId!==actor||r.handover_id!==handover||r.side!==side||r.request_id!==id||!sha256Pattern.test(r.sha256)||!Number.isFinite(Date.parse(r.uploaded_at)))return false;
   setDone(true);router.refresh();return true;
  }catch{return false;}
 }
 if(done)return <p role="status" className="notice">Foto protegida confirmada.</p>;
 if(!configured)return <p className="notice">La clave de evidencias aún no está configurada.</p>;
 return <EvidenceCapture variant="handover" position={0} pointName={side==="outgoing"?"Guardia saliente":"Guardia entrante"} disabled={false} save={save}/>;
}
