import {test} from "node:test";
import assert from "node:assert/strict";
import sharp from "sharp";
import {PDFDocument} from "pdf-lib";
import {MAX_EVIDENCE_BYTES,MAX_PATROL_PDF_BYTES,rectFromDrag,validMask,validReportMeta} from "../src/patrol-evidence.mjs";
import {normalizePatrolEvidence,buildPatrolPdf,signEvidence,digestBytes} from "../src/patrol-report.mjs";
const id=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
test("manual redaction rectangles are normalized and bounded",()=>{
 const r=rectFromDrag({x:.8,y:.7},{x:.25,y:.2});
 assert.ok(validMask(r));assert.equal(r.x,.25);assert.equal(r.y,.2);assert.ok(Math.abs(r.w-.55)<1e-9);
 assert.equal(rectFromDrag({x:.2,y:.2},{x:.201,y:.201}),null);
 assert.equal(validMask({x:.9,y:.9,w:.2,h:.2}),false);
 assert.deepEqual(rectFromDrag({x:-5,y:0},{x:2,y:3}),{x:0,y:0,w:1,h:1});
});
test("dedicated HMAC interoperates with database and is bound to payload",()=>{
 const secret="11".repeat(32);assert.equal(signEvidence(secret,"test-message"),"c99f5b947c9313709dc21573dd7bc6d19732b6922d4b28b789797a022767de2d");
 assert.notEqual(signEvidence(secret,"test-message"),signEvidence(secret,"other-message"));assert.throws(()=>signEvidence("bad","x"));
});
test("server recompresses JPEG and strips EXIF, rejects invalid image bytes",async()=>{
 const input=await sharp({create:{width:1300,height:900,channels:3,background:"#145078"}}).jpeg().withMetadata({exif:{IFD0:{Artist:"SYNTHETIC-PRIVATE-ARTIST"}}}).toBuffer();
 const output=await normalizePatrolEvidence(input),m=await sharp(output).metadata();
 assert.ok(output.length<=MAX_EVIDENCE_BYTES);assert.equal(m.format,"jpeg");assert.ok(m.width<=1000&&m.height<=1000);assert.equal(m.exif,undefined);assert.equal(m.icc,undefined);
 assert.ok(!output.includes(Buffer.from("SYNTHETIC-PRIVATE-ARTIST")));
 await assert.rejects(normalizePatrolEvidence(Buffer.alloc(120,1)));
 await assert.rejects(normalizePatrolEvidence(await sharp({create:{width:60,height:60,channels:3,background:"#fff"}}).png().toBuffer()));
});
function manifest(points){return {run_id:id(1),shift_id:id(2),organization_name:"Empresa ficticia",route_name:"Rondín nocturno",route_version:1,site_name:"Instalación ficticia",post_name:"Caseta",guard_name:"Operador ficticio",started_at:"2026-12-20T23:00:00.000Z",closed_at:"2026-12-20T23:30:00.000Z",time_zone:"America/Tijuana",status:"completed",close_reason:null,total_points:points.length,visited_points:points.filter(p=>p.recorded_at).length,unverified_points:points.filter(p=>p.recorded_at&&p.location_status!=="inside").length,points};}
const point=(position,jpeg,visited=true)=>({position,point_code:"P-"+position,name:"Acceso "+position+(position===1?" — " + "A".repeat(80):""),recorded_at:visited?"2026-12-20T23:10:00.000Z":null,location_status:visited?"inside":null,latitude:visited?32.5:null,longitude:visited?-117:null,distance_m:visited?0:null,accuracy_m:visited?9:null,jpeg_b64:jpeg?.toString("base64")??null,redactions:jpeg?1:null});
test("actual 50-photo patrol PDF is valid, ordered and under five megabytes",async()=>{
 let state=12345;const noise=Buffer.alloc(900*800*3);for(let i=0;i<noise.length;i++){state=(Math.imul(state,1664525)+1013904223)>>>0;noise[i]=state>>>24;}
 const input=await sharp(noise,{raw:{width:900,height:800,channels:3}}).jpeg({quality:75}).toBuffer();
 const photo=await normalizePatrolEvidence(input);assert.ok(photo.length>1000&&photo.length<=MAX_EVIDENCE_BYTES);
 const data=manifest(Array.from({length:50},(_,i)=>point(i+1,photo)));
 const {bytes,imageCount,pageCount}=await buildPatrolPdf(data);
 assert.equal(imageCount,50);assert.equal(pageCount,26);assert.ok(bytes.length<=MAX_PATROL_PDF_BYTES);assert.equal((await PDFDocument.load(bytes)).getPageCount(),26);
 assert.ok(validReportMeta({run_id:id(1),sha256:digestBytes(bytes),size_bytes:bytes.length,image_count:50,generated_at:"2026-12-20T23:30:00Z"},id(1)));
 console.log("50 photos:",bytes.length,"bytes");
});
test("incomplete report includes missing evidence and all planned points; malformed manifest rejected",async()=>{
 const jpeg=await sharp({create:{width:90,height:90,channels:3,background:"#6290aa"}}).jpeg().toBuffer();
 const data={...manifest([point(1,jpeg),point(2,null,false),point(3,null,false)]),status:"incomplete",close_reason:"shift_closed"};
 const result=await buildPatrolPdf(data);assert.equal(result.imageCount,1);assert.equal(result.pageCount,3);assert.equal((await PDFDocument.load(result.bytes)).getPageCount(),3);
 await assert.rejects(buildPatrolPdf({...data,visited_points:3}));
 await assert.rejects(buildPatrolPdf({...data,points:[point(3,jpeg),...data.points.slice(1)]}));
});
test("report cover accepts maximum-length tenant, site, post, guard and route names without dropping content to fit",async()=>{
 const m={...manifest([{...point(1,null),point_code:"W".repeat(32),name:"W".repeat(100)}]),organization_name:"W".repeat(160),site_name:"W".repeat(160),post_name:"W".repeat(160),guard_name:"W".repeat(160),route_name:"W".repeat(100),status:"incomplete",close_reason:"shift_closed"};
 const {bytes,pageCount}=await buildPatrolPdf(m);assert.equal(pageCount,2);assert.equal((await PDFDocument.load(bytes)).getPageCount(),2);
});
