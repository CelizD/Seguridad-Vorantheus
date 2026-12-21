"use client";
import {useRef,useState} from "react";
import {useRouter} from "next/navigation";
import {sha256Pattern} from "../../../../../patrol-evidence.mjs";
import {isUuid} from "../../../../../identity.mjs";
import {EvidenceCapture} from "../../../../guard/patrols/evidence";
export function FindingPhotoCapture({organization,actor,site,finding,revision,configured}:{organization:string;actor:string;site:string;finding:string;revision:number;configured:boolean}){
 const router=useRouter(),last=useRef<{digest:string;redactions:number;revision:number;id:string}|null>(null),[notice,setNotice]=useState("");
 async function save(blob:Blob,redactions:number){
  if(!configured||!navigator.onLine)return false;
  try{
   const digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",await blob.arrayBuffer())),x=>x.toString(16).padStart(2,"0")).join("");
   if(!last.current||last.current.digest!==digest||last.current.redactions!==redactions||last.current.revision!==revision)last.current={digest,redactions,revision,id:crypto.randomUUID()};
   const id=last.current.id,p=new URLSearchParams({org:organization,site,finding,revision:String(revision),request:id,redactions:String(redactions)});
   const response=await fetch("/api/supervision/evidence?"+p,{method:"POST",headers:{"Content-Type":"image/jpeg"},body:blob,credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
   const data=await response.json(),r=data.receipt;
   if(!response.ok||!data.ok||!r||r.organizationId!==organization||r.siteId!==site||r.userId!==actor||r.finding_id!==finding||r.revision!==revision||r.request_id!==id||!isUuid(r.photo_id)||!sha256Pattern.test(r.sha256)||!Number.isFinite(Date.parse(r.uploaded_at)))return false;
   last.current=null;setNotice("Evidencia protegida confirmada.");router.refresh();return true;
  }catch{return false;}
 }
 if(!configured)return <p className="notice">La clave de evidencias aún no está configurada.</p>;
 return <>{notice&&<p role="status" className="notice">{notice}</p>}<EvidenceCapture variant="supervision" position={0} pointName={"Hallazgo · revisión "+revision} disabled={false} save={save}/></>;
}
