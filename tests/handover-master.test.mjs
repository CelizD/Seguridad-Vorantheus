import test from "node:test";
import assert from "node:assert/strict";
import sharp from "sharp";
import {PDFDocument} from "pdf-lib";
import {digestBytes} from "../src/patrol-report.mjs";
import {buildHandoverMaster} from "../src/handover-master.mjs";
import {validMasterMeta} from "../src/handover-master-meta.mjs";
const id="00000000-0000-4000-8000-000000000001",shift="00000000-0000-4000-8000-000000000002",time="2026-12-20T12:00:00Z",trace="100,100;200,200;300,150;400,300";
async function fixture(){
 const jpg=await sharp({create:{width:100,height:100,channels:3,background:"#7799cc"}}).jpeg().toBuffer();
 const participant={name:"Guardia ficticio",shift_id:shift,signed_at:time,uploaded_at:time,strokes:trace,consent_version:"handover-v1",signature_sha256:digestBytes(Buffer.from(trace)),snapshot_sha256:"a".repeat(64),photo_sha256:digestBytes(jpg),jpeg_b64:jpg.toString("base64"),redactions:0};
 return {handover_id:id,shift_id:shift,organization_name:"Empresa de prueba",site_name:"Sitio",post_name:"Puesto",time_zone:"UTC",starts_at:time,ends_at:time,prepared_at:time,received_at:time,logbook_count:1,open_visitor_count:0,open_incident_count:0,visitors_in:2,visitors_out:1,participants:[{...participant,side:"outgoing"},{...participant,side:"incoming"}],attendance:[{kind:"in",recorded_at:time,location_status:"missing",source:"online"},{kind:"out",recorded_at:time,location_status:"missing",source:"online"}],logbook:[{recorded_at:time,category:"routine",body:"Registro sintético ".repeat(100)}],incidents:[],patrols:[]};
}
test("master PDF loads, includes multiple pages, bounded and digest validated",async()=>{
 const m=await fixture(),r=await buildHandoverMaster(m),doc=await PDFDocument.load(r.bytes);
 assert.ok(r.bytes.length<4000000);assert.equal(doc.getPageCount(),r.pageCount);assert.ok(r.pageCount>=4);
 assert.equal(validMasterMeta({handover_id:id,sha256:digestBytes(r.bytes),size_bytes:r.bytes.length,generated_at:time},id),true);
});
test("invalid participant evidence and excess records fail closed",async()=>{
 const m=await fixture();m.participants[0].photo_sha256="0".repeat(64);await assert.rejects(buildHandoverMaster(m));
 const large=await fixture();large.logbook=Array(151).fill(large.logbook[0]);await assert.rejects(buildHandoverMaster(large));
});
