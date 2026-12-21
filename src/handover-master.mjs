import {PDFDocument,StandardFonts,rgb} from "pdf-lib";
import {isUuid} from "./identity.mjs";
import {digestBytes} from "./patrol-report.mjs";
import {SIGNATURE_VERSION,signatureConsent,validSignatureStrokes} from "./handover-signature.mjs";
import {MAX_EVIDENCE_BYTES,MAX_PATROL_PDF_BYTES,sha256Pattern} from "./patrol-evidence.mjs";
const pageSize=[595.28,841.89],ink=rgb(.08,.14,.22),navy=rgb(.06,.17,.26),muted=rgb(.27,.36,.43),teal=rgb(.04,.39,.45);
function clean(font,value){
 return Array.from(String(value??"—").normalize("NFC").replace(/[\x00-\x1f\x7f]/g," ")).map(c=>{try{font.encodeText(c);return c;}catch{return "?";}}).join("");
}
function wrap(font,value,size,width){
 const words=clean(font,value).split(/\s+/),rows=[];let line="";
 for(const word of words){
  if(font.widthOfTextAtSize((line?line+" ":"")+word,size)<=width){line+=(line?" ":"")+word;continue;}
  if(line){rows.push(line);line="";}
  for(const ch of word){if(line&&font.widthOfTextAtSize(line+ch,size)>width){rows.push(line);line="";}line+=ch;}
 }
 if(line)rows.push(line);return rows.length?rows:["—"];
}
function time(v,zone){if(v==null)return "—";const d=new Date(v);if(!Number.isFinite(d.getTime()))throw Error("Invalid date");return new Intl.DateTimeFormat("es-MX",{dateStyle:"medium",timeStyle:"medium",timeZone:zone}).format(d);}
const attendanceLabels={in:"Entrada",out:"Salida"},locLabels={not_configured:"Sin referencia",missing:"Sin ubicación",inside:"Dentro",outside:"Fuera",uncertain:"Imprecisa"},srcLabels={online:"En línea",offline_reviewed:"Diferida/revisada"},catLabels={routine:"Rutina",observation:"Observación",handover_note:"Nota de relevo",access:"Acceso",property:"Propiedad",safety:"Seguridad",other:"Otro"},sevLabels={low:"Baja",medium:"Media",high:"Alta"},statusLabels={open:"Abierto",in_review:"En revisión",resolved:"Resuelto",completed:"Completado",incomplete:"Incompleto"};
export async function buildHandoverMaster(m){
 if(!m||!isUuid(m.handover_id)||!isUuid(m.shift_id)||!Array.isArray(m.participants)||m.participants.length!==2||m.participants[0]?.side!=="outgoing"||m.participants[1]?.side!=="incoming"||!Array.isArray(m.attendance)||m.attendance.length!==2||!Array.isArray(m.logbook)||m.logbook.length>150||!Array.isArray(m.incidents)||m.incidents.length>100||!Array.isArray(m.patrols)||m.patrols.length>100)throw Error("Invalid master manifest");
 if(m.participants[0].shift_id!==m.shift_id||!isUuid(m.participants[1].shift_id)||m.participants[1].shift_id===m.shift_id||m.attendance[0]?.kind!=="in"||m.attendance[1]?.kind!=="out"||!Number.isFinite(Date.parse(m.attendance[0].recorded_at))||!Number.isFinite(Date.parse(m.attendance[1].recorded_at))||Date.parse(m.attendance[1].recorded_at)<Date.parse(m.attendance[0].recorded_at))throw Error("Invalid shift or attendance identity");
 for(const k of ["logbook_count","open_visitor_count","open_incident_count","visitors_in","visitors_out"])if(!Number.isSafeInteger(m[k])||m[k]<0)throw Error("Invalid count");
 const doc=await PDFDocument.create(),regular=await doc.embedFont(StandardFonts.Helvetica),bold=await doc.embedFont(StandardFonts.HelveticaBold),zone=m.time_zone;
 doc.setTitle("Informe maestro "+m.shift_id);doc.setAuthor("Seguridad Vorantheus");doc.setSubject("Turno y relevo operativo");
 let page,y;function newPage(){
  if(doc.getPageCount()>=180)throw Error("Page limit");
  page=doc.addPage(pageSize);page.drawRectangle({x:0,y:782,width:pageSize[0],height:60,color:navy});
  page.drawText("SEGURIDAD VORANTHEUS",{x:30,y:812,size:14,font:bold,color:rgb(1,1,1)});
  page.drawText("INFORME MAESTRO DEL TURNO",{x:30,y:793,size:10,font:regular,color:rgb(.82,.91,.93)});y=751;
 }
 function ensure(h){if(y-h<50)newPage();}
 function block(value,{size=11,font=regular,color=ink,gap=5}={}){
  for(const row of wrap(font,value,size,535)){ensure(size+5);page.drawText(row,{x:30,y,size,font,color});y-=size+4;}y-=gap;
 }
 function section(value){ensure(60);y-=9;block(value,{size:15,font:bold,color:teal,gap:8});}
 function field(k,v){block(k,{size:9,font:bold,color:muted,gap:1});block(v);}
 newPage();
 block("Entrega y recepción del turno",{size:20,font:bold,gap:13});
 for(const [k,v] of [["Empresa",m.organization_name],["Instalación / puesto",m.site_name+" / "+m.post_name],["Turno saliente",m.shift_id],["Relevo",m.handover_id],["Horario programado",time(m.starts_at,zone)+" — "+time(m.ends_at,zone)],["Preparado / recibido",time(m.prepared_at,zone)+" / "+time(m.received_at,zone)],["Zona horaria",zone]])field(k,v);
 section("Conteos al preparar el relevo");block("Bitácora: "+m.logbook_count+" · Visitantes presentes: "+m.open_visitor_count+" · Incidentes abiertos: "+m.open_incident_count);
 block("Estos conteos corresponden a la preparación; el resto del documento consolida los registros confirmados al generarse.",{size:10,color:muted});
 section("Asistencia confirmada");for(const a of m.attendance)block((attendanceLabels[a.kind]??a.kind)+" · "+time(a.recorded_at,zone)+" · "+(locLabels[a.location_status]??a.location_status)+" · "+(srcLabels[a.source]??a.source));
 for(const p of m.participants){
  if(!isUuid(p.shift_id)||p.consent_version!==SIGNATURE_VERSION||!validSignatureStrokes(p.strokes)||!sha256Pattern.test(p.snapshot_sha256)||!sha256Pattern.test(p.photo_sha256)||!sha256Pattern.test(p.signature_sha256)||digestBytes(Buffer.from(p.strokes,"utf8"))!==p.signature_sha256||typeof p.jpeg_b64!=="string"||p.jpeg_b64.length>88000||!Number.isInteger(p.redactions)||p.redactions<0||p.redactions>30)throw Error("Invalid participant evidence");
  const jpg=Buffer.from(p.jpeg_b64,"base64");if(jpg.length<100||jpg.length>MAX_EVIDENCE_BYTES||digestBytes(jpg)!==p.photo_sha256)throw Error("Photo integrity");
  newPage();section(p.side==="outgoing"?"Guardia saliente":"Guardia entrante");field("Operador",p.name);field("Turno",p.shift_id);
  field("Firma confirmada",time(p.signed_at,zone));field("Foto confirmada",time(p.uploaded_at,zone)+" · "+p.redactions+" zonas ocultadas");
  ensure(250);const photo=await doc.embedJpg(Uint8Array.from(jpg)),scale=Math.min(535/photo.width,195/photo.height);
  page.drawImage(photo,{x:30+(535-photo.width*scale)/2,y:y-205,width:photo.width*scale,height:photo.height*scale});y-=220;
  block(signatureConsent(p.side),{size:10});
  ensure(120);const w=535,h=96,base=y-h;
  page.drawRectangle({x:30,y:base,width:w,height:h,borderColor:muted,borderWidth:.7});
  for(const stroke of p.strokes.split("|")){
   const points=stroke.split(";").map(pt=>pt.split(",").map(Number));
   for(let j=1;j<points.length;j++){const [x1,y1]=points[j-1],[x2,y2]=points[j];page.drawLine({start:{x:35+x1/1000*(w-10),y:base+h-5-y1/1000*(h-10)},end:{x:35+x2/1000*(w-10),y:base+h-5-y2/1000*(h-10)},thickness:1.2,color:ink});}
  }
  y=base-15;field("SHA-256 foto",p.photo_sha256);field("SHA-256 firma",p.signature_sha256);field("SHA-256 registro firmado",p.snapshot_sha256);
  block("Confirmación operativa manuscrita; no acredita identidad biométrica ni es una firma electrónica avanzada.",{size:9,color:muted});
 }
 newPage();section("Bitácora del turno saliente ("+m.logbook.length+")");if(!m.logbook.length)block("Sin entradas registradas.");for(const e of m.logbook){ensure(65);block(time(e.recorded_at,zone)+" · "+(catLabels[e.category]??e.category),{font:bold,size:10});block(e.body);}
 section("Movimientos de visitantes");block("Entradas registradas: "+m.visitors_in+" · Salidas registradas: "+m.visitors_out+". Sin nombres de visitantes en este documento.");
 section("Incidentes reportados ("+m.incidents.length+")");if(!m.incidents.length)block("Sin incidentes registrados.");for(const i of m.incidents){ensure(80);block(time(i.reported_at,zone)+" · "+i.title,{font:bold});block((catLabels[i.category]??i.category)+" · Gravedad: "+(sevLabels[i.severity]??i.severity)+" · Estado al generar: "+(statusLabels[i.status]??i.status),{size:10});block(i.description);block("ID: "+i.id,{size:9,color:muted});}
 section("Rondines ("+m.patrols.length+")");if(!m.patrols.length)block("Sin rondines registrados.");for(const r of m.patrols){if(!isUuid(r.id)||!sha256Pattern.test(r.pdf_sha256))throw Error("Invalid patrol report");ensure(90);block(r.route_name+" · "+(statusLabels[r.status]??r.status),{font:bold});block(time(r.started_at,zone)+" — "+time(r.closed_at,zone)+" · "+r.visited+"/"+r.total+" puntos");block("ID: "+r.id,{size:9});block("SHA-256 PDF: "+r.pdf_sha256,{size:9,color:muted});}
 block("Los informes de rondín permanecen como documentos privados independientes, referenciados por ID y hash. El informe maestro no los adjunta. No incorpora capturas locales que aún no se hayan sincronizado.",{size:10,color:muted});
 const pages=doc.getPages();pages.forEach((p,i)=>{p.drawLine({start:{x:30,y:36},end:{x:565,y:36},color:muted,thickness:.6});p.drawText("Uso interno · "+m.handover_id,{x:30,y:20,size:8,font:regular,color:muted});p.drawText((i+1)+" / "+pages.length,{x:505,y:20,size:9,font:bold,color:muted});});
 const bytes=Buffer.from(await doc.save({useObjectStreams:true}));if(bytes.length>MAX_PATROL_PDF_BYTES)throw Error("Master exceeds size limit");return {bytes,pageCount:pages.length};
}
