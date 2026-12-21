"use client";
import {useRef,useState} from "react";
import {useRouter} from "next/navigation";
import {SIGNATURE_VERSION,MAX_SIGNATURE_POINTS,MAX_SIGNATURE_STROKES,encodeSignatureStrokes,validSignatureStrokes,signatureConsent,type SignaturePoint} from "../../../handover-signature.mjs";
import {sha256Pattern} from "../../../patrol-evidence.mjs";
import type {PhotoSide} from "./shared";
export function HandoverSignatureCapture({organization,actor,handover,side,configured}:{organization:string;actor:string;handover:string;side:PhotoSide;configured:boolean}){
 const router=useRouter(),canvas=useRef<HTMLCanvasElement>(null),active=useRef<{pointer:number;points:SignaturePoint[]}|null>(null),inFlight=useRef(false);
 const last=useRef<{trace:string;id:string}|null>(null);
 const [strokes,setStrokes]=useState<SignaturePoint[][]>([]),[drawing,setDrawing]=useState(false),[reviewed,setReviewed]=useState(false),[busy,setBusy]=useState(false),[done,setDone]=useState(false),[message,setMessage]=useState("");
 const count=strokes.reduce((sum,line)=>sum+line.length,0),trace=encodeSignatureStrokes(strokes),valid=validSignatureStrokes(trace);
 function point(e:React.PointerEvent<HTMLCanvasElement>){
  const r=e.currentTarget.getBoundingClientRect(),clamp=(n:number)=>Math.max(0,Math.min(1000,Math.round(n)));
  return {x:clamp((e.clientX-r.left)/r.width*1000),y:clamp((e.clientY-r.top)/r.height*1000)};
 }
 function redraw(lines:SignaturePoint[][]){
  const cv=canvas.current,ctx=cv?.getContext("2d");if(!cv||!ctx)return;
  ctx.clearRect(0,0,cv.width,cv.height);ctx.strokeStyle="#132c42";ctx.lineWidth=4;ctx.lineCap="round";ctx.lineJoin="round";
  for(const line of lines){if(line.length<2)continue;ctx.beginPath();line.forEach((p,i)=>{const x=p.x*cv.width/1000,y=p.y*cv.height/1000;if(i===0)ctx.moveTo(x,y);else ctx.lineTo(x,y);});ctx.stroke();}
 }
 function begin(e:React.PointerEvent<HTMLCanvasElement>){
  if(busy||inFlight.current||active.current||strokes.length>=MAX_SIGNATURE_STROKES||count>=MAX_SIGNATURE_POINTS-1||e.button!==0)return;
  e.currentTarget.setPointerCapture(e.pointerId);active.current={pointer:e.pointerId,points:[point(e)]};setDrawing(true);setReviewed(false);setMessage("");
 }
 function move(e:React.PointerEvent<HTMLCanvasElement>){
  const line=active.current;if(!line||line.pointer!==e.pointerId||count+line.points.length>=MAX_SIGNATURE_POINTS)return;
  const p=point(e),prev=line.points[line.points.length-1];if(p.x===prev.x&&p.y===prev.y)return;
  line.points.push(p);redraw([...strokes,line.points]);
 }
 function end(e:React.PointerEvent<HTMLCanvasElement>,accept:boolean){
  const line=active.current;if(!line||line.pointer!==e.pointerId)return;
  if(accept)move(e);
  active.current=null;setDrawing(false);
  const next=accept&&line.points.length>=2?[...strokes,line.points]:strokes;setStrokes(next);redraw(next);
 }
 function replace(next:SignaturePoint[][]){if(active.current||inFlight.current)return;setStrokes(next);setReviewed(false);setMessage("");redraw(next);}
 async function save(){
  if(!configured||!valid||!reviewed||active.current||inFlight.current||done||!navigator.onLine){setMessage("Firma completa y conexión a internet requeridas.");return;}
  inFlight.current=true;setBusy(true);setMessage("");
  try{
   if(!last.current||last.current.trace!==trace)last.current={trace,id:crypto.randomUUID()};
   const id=last.current.id,digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(trace))),x=>x.toString(16).padStart(2,"0")).join("");
   const p=new URLSearchParams({org:organization,handover,side,request:id,consent:SIGNATURE_VERSION});
   const response=await fetch("/api/guard/handover-signature?"+p,{method:"POST",headers:{"Content-Type":"text/plain"},body:trace,credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
   const data=await response.json(),r=data.receipt;
   if(!response.ok||!data.ok||!r||r.organizationId!==organization||r.userId!==actor||r.handover_id!==handover||r.side!==side||r.request_id!==id||r.consent_version!==SIGNATURE_VERSION||r.signature_sha256!==digest||!sha256Pattern.test(r.snapshot_sha256)||!Number.isFinite(Date.parse(r.signed_at)))throw Error("Unconfirmed");
   setStrokes([]);redraw([]);last.current=null;setDone(true);router.refresh();
  }catch{setMessage("No se confirmó la firma. Conserva la pantalla y reintenta, o consulta el estado antes de volver a firmar.");}
  finally{inFlight.current=false;setBusy(false);}
 }
 if(done)return <p role="status" className="notice">Firma registrada.</p>;
 if(!configured)return <p className="notice">La clave de evidencias aún no está configurada.</p>;
 return <section className="evidence-capture"><h2>Mi firma de relevo</h2><p>{signatureConsent(side)} La firma se vincula al registro preliminar mostrado, no al PDF final.</p>
 <canvas ref={canvas} width={800} height={320} aria-label="Área de firma manuscrita" style={{width:"100%",height:"auto",background:"white",border:"1px solid #b9c6d2",borderRadius:8,touchAction:"none",cursor:"crosshair"}} onPointerDown={begin} onPointerMove={move} onPointerUp={e=>end(e,true)} onPointerCancel={e=>end(e,false)} onLostPointerCapture={e=>end(e,false)}/>
 <div className="mask-actions"><button type="button" className="secondary" disabled={busy||drawing||!strokes.length} onClick={()=>replace(strokes.slice(0,-1))}>Deshacer trazo</button><button type="button" className="secondary" disabled={busy||drawing||!strokes.length} onClick={()=>replace([])}>Limpiar firma</button></div>
 <label className="check-label"><input type="checkbox" checked={reviewed} disabled={!valid||busy||drawing} onChange={e=>setReviewed(e.target.checked)}/>Confirmo que esta es mi firma y deseo registrarla.</label>
 <button type="button" disabled={!valid||!reviewed||busy||drawing} onClick={()=>void save()}>{busy?"Confirmando firma…":"Confirmar firma"}</button>
 {message&&<p role="status" className="notice">{message}</p>}</section>;
}
