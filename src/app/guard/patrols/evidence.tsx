"use client";
import {useEffect,useRef,useState} from "react";
import {MAX_MASKS,paintMaskedImage,rectFromDrag,validReportMeta,type Mask,type ReportMeta} from "../../../patrol-evidence.mjs";
import {MAX_LOCAL_JPEG} from "../../../patrol-queue.mjs";
type Coords={x:number;y:number};
async function jpegBlob(canvas:HTMLCanvasElement){
 for(const quality of [.82,.64,.48,.32,.22]){
  const blob=await new Promise<Blob|null>(res=>canvas.toBlob(res,"image/jpeg",quality));
  if(blob&&blob.size>=100&&blob.size<=MAX_LOCAL_JPEG)return blob;
 }
 throw Error("Image too large");
}
export function EvidenceCapture({position,pointName,disabled,save,variant}:{variant?:"handover"|"supervision"|"form";position:number;pointName:string;disabled:boolean;save:(blob:Blob,redactions:number)=>Promise<boolean>}){
 const source=useRef<HTMLCanvasElement|null>(null),preview=useRef<HTMLCanvasElement>(null),drag=useRef<Coords|null>(null),mounted=useRef(true),busyRef=useRef(false);
 const [masks,setMasks]=useState<Mask[]>([]),[loaded,setLoaded]=useState(false),[reviewed,setReviewed]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState("");
 useEffect(()=>{mounted.current=true;return()=>{mounted.current=false;if(source.current){source.current.width=0;source.current.height=0;}};},[]);
 function redraw(next=masks,temporary?:Mask|null){if(source.current&&preview.current)paintMaskedImage(preview.current,source.current,temporary?[...next,temporary]:next);}
 function reset(){
  if(source.current){source.current.width=0;source.current.height=0;source.current=null;}if(preview.current){preview.current.width=0;preview.current.height=0;}
  drag.current=null;setLoaded(false);setMasks([]);setReviewed(false);setMessage("");
 }
 async function read(file?:File){
  if(!file||busyRef.current||disabled)return;busyRef.current=true;setBusy(true);reset();let bitmap:ImageBitmap|undefined;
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
  if(disabled||busyRef.current||!reviewed)return;
  busyRef.current=true;setBusy(true);setMessage("");
  try{
   if(!source.current||!preview.current)throw Error("Missing image");
   redraw();const blob=await jpegBlob(preview.current);
   if(!mounted.current)return;
   if(await save(blob,masks.length)){if(mounted.current)reset();}
   else if(mounted.current)setMessage("No quedó guardada la evidencia. Conserva esta pantalla y vuelve a intentarlo.");
  }catch{if(mounted.current)setMessage("No se pudo preparar o guardar la fotografía. Intenta otra foto.");}
  finally{busyRef.current=false;if(mounted.current)setBusy(false);}
 }
 const locked=disabled||busy;
 return <section className="evidence-capture"><h2>{variant==="handover"?"Mi fotografía de relevo":"Fotografía de evidencia"}</h2><p className="muted">{variant==="handover"?`${pointName}. Oculta rostros de terceros, placas y datos sensibles del fondo.`:(variant==="supervision"||variant==="form")?`${pointName}. Oculta rostros, placas y datos sensibles antes de enviar.`:`Punto ${position} · ${pointName}. Oculta placas, rostros y cualquier dato sensible antes de enviar.`} La foto original no se sube.</p>
 <label className="evidence-file">Tomar / seleccionar foto<input type="file" accept="image/*" capture={variant==="handover"?"user":"environment"} disabled={locked} onChange={e=>{void read(e.currentTarget.files?.[0]);e.currentTarget.value="";}}/></label>
 <div className={loaded?"evidence-preview":"evidence-preview hidden"}><canvas ref={preview} aria-label="Vista previa de foto: arrastra para ocultar zonas" onPointerDown={e=>{if(locked||masks.length>=MAX_MASKS)return;e.currentTarget.setPointerCapture(e.pointerId);drag.current=coords(e);setReviewed(false);}} onPointerMove={e=>{if(drag.current&&!locked)redraw(masks,rectFromDrag(drag.current,coords(e)));}} onPointerUp={e=>{if(!drag.current)return;const rect=rectFromDrag(drag.current,coords(e));drag.current=null;const next=rect&&masks.length<MAX_MASKS?[...masks,rect]:masks;setMasks(next);setReviewed(false);redraw(next);}} onPointerCancel={()=>{drag.current=null;redraw();}}/></div>
 {loaded&&<><p className="muted">Arrastra el dedo sobre cada área a ocultar. {masks.length} / {MAX_MASKS} zonas.</p><div className="mask-actions"><button className="secondary" onClick={undo} disabled={locked||!masks.length}>Deshacer zona</button><button className="secondary" onClick={()=>{setMasks([]);setReviewed(false);redraw([]);}} disabled={locked||!masks.length}>Limpiar máscaras</button><button className="secondary" onClick={reset} disabled={locked}>Usar otra foto</button></div>
 <label className="check-label"><input type="checkbox" checked={reviewed} disabled={locked} onChange={e=>setReviewed(e.target.checked)}/>{variant==="handover"?"Revisé mi foto; no se ven terceros, placas ni datos sensibles del fondo.":"Revisé la foto y no se ven rostros, placas ni datos sensibles."}</label>
 <button onClick={()=>void upload()} disabled={disabled||busy||!reviewed}>{busy?"Guardando fotografía…":"Guardar evidencia protegida"}</button></>}
 {message&&<p role="status" className="notice">{message}</p>}

 </section>;
}
export async function requestPatrolReport(organizationId:string,runId:string,own:boolean):Promise<ReportMeta|null>{
 try{
  const response=await fetch("/api/guard/patrol-report",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({organizationId,runId,own}),credentials:"same-origin",cache:"no-store",signal:AbortSignal.timeout(55000)});
  const data=await response.json();return response.ok&&data.ok&&validReportMeta(data.report,runId)?data.report:null;
 }catch{return null;}
}
export function ReportActions({organization,runId,own,report,closed,configured,temporaries,pendingLocal=false}:{organization:string;runId:string;own:boolean;report:ReportMeta|null;closed:boolean;configured:boolean;temporaries:number;pendingLocal?:boolean}){
 const [current,setCurrent]=useState(report),[busy,setBusy]=useState(false),[message,setMessage]=useState("");const busyRef=useRef(false);
 async function generate(){
  if(busyRef.current||current||!configured||pendingLocal||!navigator.onLine)return;
  busyRef.current=true;setBusy(true);setMessage("");const r=await requestPatrolReport(organization,runId,own);
  if(r){setCurrent(r);setMessage("PDF confirmado. Fotografías temporales eliminadas.");}else setMessage("No se confirmó el PDF. Las fotografías no se eliminan sin documento confirmado. Reintenta o actualiza para consultar el estado.");
  busyRef.current=false;setBusy(false);
 }
 const href="/api/guard/patrol-report?"+new URLSearchParams({org:organization,run:runId,own:String(own)});
 return <section className="card section-card patrol-control"><h2>Informe de rondín</h2>
 {current?<><p><strong>PDF disponible</strong> · {(current.size_bytes/1000000).toFixed(2)} MB · {current.image_count} fotos</p><p className="muted">No se conservan imágenes temporales en la base activa. El documento contiene las fotografías protegidas.</p><a className="guard-primary" href={href} download>Descargar PDF</a><small className="report-digest">SHA-256: {current.sha256}</small></>:<><p className="muted">{temporaries} fotos protegidas pendientes de consolidar. El tamaño del PDF está limitado a 4 MB, por debajo de 5 MB.</p>{pendingLocal&&<p className="notice">Primero resuelve los registros locales pendientes. El informe solo incluye lo confirmado en el servidor.</p>}{!configured&&<p role="alert" className="notice">El servidor aún no tiene configurada la clave de evidencias.</p>}{closed?<button disabled={busy||!configured||pendingLocal} onClick={()=>void generate()}>{busy?"Generando PDF…":"Generar y guardar PDF"}</button>:<p>Se generará después de cerrar el recorrido.</p>}</>}
 {message&&<p className="notice" role="status">{message}</p>}</section>;
}
