import sharp from "sharp";
import {createHash,createHmac} from "node:crypto";
import {PDFDocument,StandardFonts,rgb} from "pdf-lib";
import {MAX_EVIDENCE_INPUT,MAX_EVIDENCE_BYTES,MAX_PATROL_PDF_BYTES,validEvidenceKey} from "./patrol-evidence.mjs";
import {isUuid} from "./identity.mjs";
export const digestBytes=bytes=>createHash("sha256").update(bytes).digest("hex");
export function signEvidence(key,message){
 if(!validEvidenceKey(key)||typeof message!=="string")throw Error("Evidence configuration missing");
 return createHmac("sha256",Buffer.from(key,"hex")).update(message).digest("hex");
}
export async function normalizePatrolEvidence(input){
 if(!Buffer.isBuffer(input)||input.length<100||input.length>MAX_EVIDENCE_INPUT)throw Error("Invalid image size");
 const image=sharp(input,{limitInputPixels:16000000,failOn:"warning"});
 const meta=await image.metadata();
 if(meta.format!=="jpeg"||!meta.width||!meta.height||meta.pages>1)throw Error("JPEG required");
 for(const size of [1000,800,640,480,320]){
  for(const quality of [78,64,50,36]){
   const out=await sharp(input,{limitInputPixels:16000000,failOn:"warning"}).rotate().flatten({background:"#ffffff"}).resize({width:size,height:size,fit:"inside",withoutEnlargement:true}).jpeg({quality,mozjpeg:true}).toBuffer();
   if(out.length<=MAX_EVIDENCE_BYTES&&out.length>=100)return out;
  }
 }
 throw Error("Cannot compress evidence");
}
const statusLabels={completed:"COMPLETADO",incomplete:"INCOMPLETO"};
const gpsLabels={inside:"Dentro del radio",outside:"Fuera del radio",uncertain:"GPS impreciso",missing:"Sin ubicación",not_configured:"Sin referencia GPS"};
const A4=[595.28,841.89],navy=rgb(.063,.169,.259),teal=rgb(.047,.416,.486),muted=rgb(.29,.37,.44),light=rgb(.94,.96,.97),ink=rgb(.08,.14,.22);
function clean(font,value){
 return Array.from(String(value??"—").normalize("NFC").replace(/[\x00-\x1f\x7f]/g," ")).map(ch=>{try{font.encodeText(ch);return ch;}catch{return "?";}}).join("");
}
function lines(font,value,size,width){
 const source=clean(font,value);let line="",out=[];
 for(const word of source.split(/\s+/)){
  if(font.widthOfTextAtSize((line?line+" ":"")+word,size)<=width){line+=(line?" ":"")+word;continue;}
  if(line){out.push(line);line="";}
  for(const ch of word){if(line&&font.widthOfTextAtSize(line+ch,size)>width){out.push(line);line="";}line+=ch;}
 }
 if(line)out.push(line);return out.length?out:["—"];
}
function textBlock(page,font,value,x,y,size,width,color=ink,leading=size+4,maxLines=8){
 let ls=lines(font,value,size,width);
 if(ls.length>maxLines){ls=ls.slice(0,maxLines);let last=ls[maxLines-1];while(last&&font.widthOfTextAtSize(last+"...",size)>width)last=last.slice(0,-1);ls[maxLines-1]=last+"...";}
 for(const l of ls){page.drawText(l,{x,y,size,font,color});y-=leading;}return y;
}
function time(value,zone){
 if(value==null)return "—";
 const d=new Date(value);if(!Number.isFinite(d.getTime()))throw Error("Invalid report time");
 return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"medium",timeZone:zone}).format(d);
}
export async function buildPatrolPdf(manifest){
 if(!manifest||!isUuid(manifest.run_id)||!isUuid(manifest.shift_id)||!Object.hasOwn(statusLabels,manifest.status)||!Array.isArray(manifest.points)||manifest.points.length<1||manifest.points.length>50||manifest.total_points!==manifest.points.length||!Number.isInteger(manifest.visited_points)||!Number.isInteger(manifest.unverified_points))throw Error("Invalid manifest");
 const doc=await PDFDocument.create(),regular=await doc.embedFont(StandardFonts.Helvetica),bold=await doc.embedFont(StandardFonts.HelveticaBold);
 doc.setTitle("Informe de rondín "+manifest.run_id);doc.setAuthor("Seguridad Vorantheus");doc.setSubject("Registro operativo de rondín");
 const totalPages=1+Math.ceil(manifest.points.length/2);
 function page(index){
  const p=doc.addPage(A4);p.drawRectangle({x:0,y:783,width:A4[0],height:59,color:navy});p.drawText("SEGURIDAD VORANTHEUS",{x:30,y:810,size:15,font:bold,color:rgb(1,1,1)});
  p.drawText("INFORME DE RONDÍN",{x:30,y:792,size:9,font:regular,color:rgb(.8,.9,.92)});
  p.drawLine({start:{x:30,y:36},end:{x:A4[0]-30,y:36},thickness:.7,color:muted});
  p.drawText("Uso interno · "+manifest.run_id,{x:30,y:20,size:8,font:regular,color:muted});
  p.drawText(index+" / "+totalPages,{x:510,y:20,size:9,font:bold,color:muted});return p;
 }
 const cover=page(1);let y=751;
 const fields=[["Empresa",manifest.organization_name],["Instalación",manifest.site_name],["Puesto",manifest.post_name],["Guardia",manifest.guard_name],["Inicio",time(manifest.started_at,manifest.time_zone)],["Fin",time(manifest.closed_at,manifest.time_zone)],["Turno",manifest.shift_id],["Versión de ruta",manifest.route_version],["Resultado",manifest.visited_points+" de "+manifest.total_points+" QR registrados · "+manifest.unverified_points+" sin GPS verificado"]];
 if(manifest.status==="incomplete")fields.push(["Motivo",manifest.close_reason==="shift_closed"?"Turno finalizado":"Interrumpido por operador"]);
 // Fit the actual wrapped values, never truncate identifiers or overlap the footer.
 const options=[{title:22,body:12,gap:8},{title:19,body:11,gap:5},{title:17,body:10,gap:4}];
 const layout=options.find(({title,body,gap})=>751-lines(bold,manifest.route_name,title,535).length*(title+5)-26-fields.reduce((sum,[,v])=>sum+16+lines(regular,v,body,535).length*(body+3)+gap,0)>=104);
 if(!layout)throw Error("Report cover cannot fit");
 y=textBlock(cover,bold,manifest.route_name,30,y,layout.title,535,ink,layout.title+5,Infinity);
 y=textBlock(cover,bold,statusLabels[manifest.status],30,y-7,14,535,teal,19);
 for(const [k,v] of fields){cover.drawText(k.toUpperCase(),{x:30,y:y-3,size:9,font:bold,color:muted});y=textBlock(cover,regular,v,30,y-16,layout.body,535,ink,layout.body+3,Infinity)-layout.gap;}
 textBlock(cover,regular,"Las ubicaciones son muestras puntuales del dispositivo. La lectura QR y la ubicación no acreditan presencia de forma irrefutable. Las fotos se procesan con ocultamiento manual antes de generar este documento.",30,y-4,9,535,muted,12,4);
 let count=0,visited=0,unverified=0;
 for(let i=0;i<manifest.points.length;i+=2){
  const p=page(2+i/2);
  for(let j=0;j<2&&i+j<manifest.points.length;j++){
   const point=manifest.points[i+j];if(!point||point.position!==i+j+1||typeof point.point_code!=="string"||typeof point.name!=="string")throw Error("Invalid report point");
   if(point.recorded_at){visited++;if(point.location_status!=="inside")unverified++;if(!Object.hasOwn(gpsLabels,point.location_status))throw Error("Invalid GPS state");}
   else if(point.jpeg_b64!==null&&point.jpeg_b64!==undefined)throw Error("Photo without visit");
   const top=756-j*352,boxY=top-330;
   p.drawRectangle({x:30,y:boxY,width:535,height:340,color:light});
   const heading=point.position+". "+point.point_code+" · "+point.name;
   const headingSize=lines(bold,heading,13,506).length<=3?13:11;
   let yy=textBlock(p,bold,heading,42,top-9,headingSize,506,ink,headingSize+3,Infinity);
   yy=textBlock(p,regular,point.recorded_at?"QR registrado · "+time(point.recorded_at,manifest.time_zone):"QR pendiente",42,yy-2,10,506,ink,14,2);
   yy=textBlock(p,regular,point.recorded_at?(gpsLabels[point.location_status]+(point.accuracy_m!=null?" · Precisión ±"+point.accuracy_m+" m":"")+(point.distance_m!=null?" · Distancia "+point.distance_m+" m":"")):"Sin registro de ubicación",42,yy,10,506,muted,14,2);
   if(point.capture_source==="deferred")yy=textBlock(p,regular,"Captura diferida · "+time(point.captured_at,manifest.time_zone)+" (hora del dispositivo, por revisar)",42,yy,9,506,muted,12,2);
   if(point.latitude!=null&&point.longitude!=null){
    if(!Number.isFinite(Number(point.latitude))||!Number.isFinite(Number(point.longitude)))throw Error("Invalid coordinates");
    yy=textBlock(p,regular,"Ubicación: "+Number(point.latitude).toFixed(5)+", "+Number(point.longitude).toFixed(5),42,yy,10,506,muted,14);
   }
   const bottom=boxY+12,available=Math.max(70,yy-bottom-22);
   if(point.jpeg_b64){
    if(typeof point.jpeg_b64!=="string"||point.jpeg_b64.length>88000||!Number.isInteger(point.redactions)||point.redactions<0||point.redactions>30)throw Error("Invalid evidence");
    const raw=Buffer.from(point.jpeg_b64,"base64");if(raw.length<100||raw.length>MAX_EVIDENCE_BYTES)throw Error("Evidence size");
    const photo=await doc.embedJpg(Uint8Array.from(raw));const scale=Math.min(506/photo.width,available/photo.height);
    p.drawImage(photo,{x:42+(506-photo.width*scale)/2,y:bottom+16,width:photo.width*scale,height:photo.height*scale});
    p.drawText("Evidencia · "+point.redactions+" zonas ocultadas por el operador",{x:42,y:bottom,size:9,font:regular,color:muted});count++;
   }else p.drawText("Sin fotografía de evidencia",{x:42,y:bottom+Math.min(76,available/2),size:12,font:bold,color:muted});
  }
 }
 if(visited!==manifest.visited_points||unverified!==manifest.unverified_points)throw Error("Manifest count mismatch");
 const bytes=Buffer.from(await doc.save({useObjectStreams:true}));
 if(bytes.length>MAX_PATROL_PDF_BYTES)throw Error("PDF exceeds configured size");
 return {bytes,imageCount:count,pageCount:totalPages};
}
