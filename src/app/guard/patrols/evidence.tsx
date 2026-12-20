"use client";
import {useEffect,useRef,useState} from "react";
import {MAX_EVIDENCE_INPUT,MAX_MASKS,paintMaskedImage,rectFromDrag,validReportMeta,sha256Pattern,type Mask,type ReportMeta} from "../../../patrol-evidence.mjs";
type Coords={x:number;y:number};
async function jpegBlob(canvas:HTMLCanvasElement){
 for(const quality of [.88,.72,.55,.4]){
  const blob=await new Promise<Blob|null>(res=>canvas.toBlob(res,"image/jpeg",quality));
  if(blob&&blob.size>=100&&blob.size<=MAX_EVIDENCE_INPUT)return blob;
 }
 throw Error("Image too large");
}
export function EvidenceCapture({organization,runId,position,pointName,disabled}:{organization:string;runId:string;position:number;pointName:string;disabled:boolean}){
 const source=useRef<HTMLCanvasElement|null>(null),preview=useRef<HTMLCanvasElement>(null),drag=useRef<Coords|null>(null),pending=useRef<{blob:Blob;id:string;redactions:number}|null>(null),mounted=useRef(true),abort=useRef<AbortController|null>(null),busyRef=useRef(false);
 const [masks,setMasks]=useState<Mask[]>([]),[loaded,setLoaded]=useState(false),[reviewed,setReviewed]=useState(false),[busy,setBusy]=useState(false),[retry,setRetry]=useState(false),[message,setMessage]=useState("");
 useEffect(()=>{mounted.current=true;return()=>{mounted.current=false;abort.current?.abort();if(source.current){source.current.width=0;source.current.height=0;}pending.current=null;};},[]);
 function redraw(next=masks,temporary?:Mask|null){if(source.current&&preview.current)paintMaskedImage(preview.current,source.current,temporary?[...next,temporary]:next);}
 function reset(){
  if(source.current){source.current.width=0;source.current.height=0;source.current=null;}if(preview.current){preview.current.width=0;preview.current.height=0;}
  pending.current=null;drag.current=null;setLoaded(false);setMasks([]);setReviewed(false);setRetry(false);setMessage("");
 }
 async function read(file?:File){
  if(!file||busyRef.current||disabled||retry)return;busyRef.current=true;setBusy(true);reset();let bitmap:ImageBitmap|undefined;
  try{
   if(file.size<100||file.size>10*1024*1024||!file.type.startsWith("image/"))throw Error();
   bitmap=await createImageBitmap(file,{resizeWidth:1400,resizeQuality:"high"});
   if(!mounted.current)return;
   if(bitmap.width<1||bitmap.height<1||bitmap.width>1400||bitmap.height>2800)throw Error();
   const scale=Math.min(1,1400/Math.max(bitmap.width,bitmap.height)),cv=document.createElement("canvas");
   cv.width=Math.max(1,Math.round(bitmap.width*scale));cv.height=Math.max(1,Math.round(bitmap.height*scale));
   const ctx=cv.getContext("2d");if(!ctx)throw Error();ctx.fillStyle="#fff";ctx.fillRect(0,0,cv.width,cv.height);ctx.drawImage(bitmap,0,0,cv.width,cv.height);
   source.current=cv;setLoaded(true);redraw([]);
  }catch{if(mounted.current)setMessage("No se pudo abrir la imagen. Prueba otra foto.");}
  finally{bitmap?.close();busyRef.current=false;if(mounted.current)setBusy(false);}
 }
 function coords(event:React.PointerEvent<HTMLCanvasElement>):Coords{
  const box=event.currentTarget.getBoundingClientRect();
  return {x:(event.clientX-box.left)/box.width,y:(event.clientY-box.top)/box.height};
 }
 function undo(){const next=masks.slice(0,-1);setMasks(next);setReviewed(false);redraw(next);}
 async function upload(){
  if(disabled||busyRef.current||!navigator.onLine||(!reviewed&&!pending.current))return;
  busyRef.current=true;setBusy(true);setMessage("");
  try{
   if(!pending.current){
    if(!source.current||!preview.current)throw Error("Missing image");
    redraw();const blob=await jpegBlob(preview.current);pending.current={blob,id:crypto.randomUUID(),redactions:masks.length};
   }
   if(!mounted.current)return;
   const item=pending.current,query=new URLSearchParams({org:organization,run:runId,position:String(position),request:item.id,redactions:String(item.redactions)});
   abort.current=new AbortController();
   const response=await fetch("/api/guard/patrol-evidence?"+query,{method:"POST",headers:{"Content-Type":"image/jpeg"},body:item.blob,credentials:"same-origin",cache:"no-store",signal:AbortSignal.any([abort.current.signal,AbortSignal.timeout(25000)])});
   const data=await response.json();
   if(!mounted.current)return;
   if(response.ok&&data.ok&&data.receipt?.run_id===runId&&data.receipt?.position===position&&data.receipt?.request_id===item.id&&sha256Pattern.test(data.receipt?.sha256??"")){
    reset();window.location.assign("/guard/patrols/"+runId);return;
   }
   if(response.status===400){pending.current=null;setRetry(false);setMessage("La foto no pudo validarse. Usa otra imagen.");}
   else if(response.status===409){pending.current=null;setRetry(false);setMessage("El punto o turno cambió. Actualiza para comprobar si la foto ya quedó registrada.");}
   else if(response.status===401||response.status===403){reset();setMessage("Sesión o permisos no disponibles. Vuelve a entrar.");}
   else{setRetry(true);setMessage("Sin confirmación. Reintenta el mismo envío o actualiza para comprobar su estado.");}
  }catch{if(mounted.current){setRetry(!!pending.current);setMessage("No se confirmó la fotografía. No se registrará como guardada sin recibo.");}}
  finally{busyRef.current=false;if(mounted.current)setBusy(false);}
 }
 const locked=disabled||busy||retry;
 return <section className="evidence-capture"><h2>Fotografía de evidencia</h2><p className="muted">Punto {position} · {pointName}. Oculta placas, rostros y cualquier dato sensible antes de enviar. La foto original no se sube.</p>
 <label className="evidence-file">Tomar / seleccionar foto<input type="file" accept="image/*" capture="environment" disabled={locked} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>
 <div className={loaded?"evidence-preview":"evidence-preview hidden"}><canvas ref={preview} aria-label="Vista previa de foto: arrastra para ocultar zonas" onPointerDown={e=>{if(locked||masks.length>=MAX_MASKS)return;e.currentTarget.setPointerCapture(e.pointerId);drag.current=coords(e);setReviewed(false);}} onPointerMove={e=>{if(drag.current&&!locked)redraw(masks,rectFromDrag(drag.current,coords(e)));}} onPointerUp={e=>{if(!drag.current)return;const rect=rectFromDrag(drag.current,coords(e));drag.current=null;const next=rect&&masks.length<MAX_MASKS?[...masks,rect]:masks;setMasks(next);setReviewed(false);redraw(next);}} onPointerCancel={()=>{drag.current=null;redraw();}}/></div>
 {loaded&&<><p className="muted">Arrastra el dedo sobre cada área a ocultar. {masks.length} / {MAX_MASKS} zonas.</p><div className="mask-actions"><button className="secondary" onClick={undo} disabled={locked||!masks.length}>Deshacer zona</button><button className="secondary" onClick={()=>{setMasks([]);setReviewed(false);redraw([]);}} disabled={locked||!masks.length}>Limpiar máscaras</button><button className="secondary" onClick={reset} disabled={locked}>Usar otra foto</button></div>
 <label className="check-label"><input type="checkbox" checked={reviewed} disabled={locked} onChange={e=>setReviewed(e.target.checked)}/>Revisé la foto y no se ven placas ni datos sensibles.</label>
 <button onClick={()=>void upload()} disabled={disabled||busy||(!reviewed&&!retry)}>{busy?"Confirmando fotografía…":retry?"Reintentar el mismo envío":"Guardar evidencia protegida"}</button></>}
 {message&&<p role="status" className="notice">{message}</p>}
 {retry&&<a className="nav-link" href={"/guard/patrols/"+runId}>Consultar estado confirmado</a>}
 </section>;
}
export async function requestPatrolReport(organizationId:string,runId:string,own:boolean):Promise<ReportMeta|null>{
 try{
  const response=await fetch("/api/guard/patrol-report",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({organizationId,runId,own}),credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
  const data=await response.json();return response.ok&&data.ok&&validReportMeta(data.report,runId)?data.report:null;
 }catch{return null;}
}
export function ReportActions({organization,runId,own,report,closed,configured,temporaries}:{organization:string;runId:string;own:boolean;report:ReportMeta|null;closed:boolean;configured:boolean;temporaries:number}){
 const [current,setCurrent]=useState(report),[busy,setBusy]=useState(false),[message,setMessage]=useState("");const busyRef=useRef(false);
 async function generate(){
  if(busyRef.current||current||!configured||!navigator.onLine)return;
  busyRef.current=true;setBusy(true);setMessage("");const r=await requestPatrolReport(organization,runId,own);
  if(r){setCurrent(r);setMessage("PDF confirmado. Fotografías temporales eliminadas.");}else setMessage("No se confirmó el PDF. Las fotografías no se eliminan sin documento confirmado. Reintenta o actualiza para consultar el estado.");
  busyRef.current=false;setBusy(false);
 }
 const href="/api/guard/patrol-report?"+new URLSearchParams({org:organization,run:runId,own:String(own)});
 return <section className="card section-card patrol-control"><h2>Informe de rondín</h2>
 {current?<><p><strong>PDF disponible</strong> · {(current.size_bytes/1000000).toFixed(2)} MB · {current.image_count} fotos</p><p className="muted">No se conservan imágenes temporales en la base activa. El documento contiene las fotografías protegidas.</p><a className="guard-primary" href={href} download>Descargar PDF</a><small className="report-digest">SHA-256: {current.sha256}</small></>:<><p className="muted">{temporaries} fotos protegidas pendientes de consolidar. El tamaño del PDF está limitado a 4 MB, por debajo de 5 MB.</p>{!configured&&<p role="alert" className="notice">El servidor aún no tiene configurada la clave de evidencias.</p>}{closed?<button disabled={busy||!configured} onClick={()=>void generate()}>{busy?"Generando PDF…":"Generar y guardar PDF"}</button>:<p>Se generará después de cerrar el recorrido.</p>}</>}
 {message&&<p className="notice" role="status">{message}</p>}</section>;
}
