import {test} from "node:test";
import assert from "node:assert/strict";
import sharp from "sharp";
import jsQR from "jsqr";
import {canManagePatrols,canViewPatrols,normalizePointCode,validPatrolName,validPointInstructions,validPointLocation,validOrderedPoints,pointQrPayload,parsePointQr,movePoint,MAX_PATROL_STEPS,MAX_PRINT_LABELS} from "../src/patrol.mjs";
import {patrolQrPng,renderPatrolLabelSheet,LABELS_PER_PAGE,labelCsp} from "../src/patrol-labels.mjs";
const uuid=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
test("patrol configuration permissions, codes, coordinates and limits",()=>{
 for(const role of ["owner","admin"])assert.equal(canManagePatrols(role)&&canViewPatrols(role),true);
 assert.equal(canManagePatrols("supervisor"),false);assert.equal(canViewPatrols("supervisor"),true);
 for(const role of ["guard","monitor","hr","auditor","staff",null])assert.equal(canViewPatrols(role),false);
 assert.equal(normalizePointCode(" p-01 "),"P-01");assert.equal(normalizePointCode("p/1"),null);
 assert.equal(validPatrolName("  "),false);assert.equal(validPatrolName("Acceso norte"),true);assert.equal(validPointInstructions("x".repeat(241)),false);
 assert.equal(validPointLocation(null,null,null),true);assert.equal(validPointLocation(0,0,10),true);assert.equal(validPointLocation(0,0,500),true);
 for(const args of [[0,null,10],[null,null,10],[91,0,10],[0,181,10],[0,0,9],[0,0,501],[NaN,0,10],[0,0,20.5]])assert.equal(validPointLocation(...args),false);
});
test("route ordered points are bounded, distinct and can be moved without mutation",()=>{
 const p=[uuid(1),uuid(2),uuid(3)];
 assert.equal(validOrderedPoints(p),true);assert.equal(validOrderedPoints([p[0],p[0]]),false);assert.equal(validOrderedPoints([]),false);
 assert.equal(validOrderedPoints(Array.from({length:MAX_PATROL_STEPS+1},(_,i)=>uuid(i))),false);
 assert.equal(validOrderedPoints(Array.from({length:MAX_PRINT_LABELS},(_,i)=>uuid(i)),MAX_PRINT_LABELS),true);
 assert.deepEqual(movePoint(p,0,1),[p[1],p[0],p[2]]);assert.deepEqual(movePoint(p,1,-1),[p[1],p[0],p[2]]);
 assert.deepEqual(p,[uuid(1),uuid(2),uuid(3)]);assert.deepEqual(movePoint(p,0,-1),p);
});
test("point QR is distinct from personnel credentials, opaque and decodable",async()=>{
 const code=uuid(15),payload=pointQrPayload(code);assert.equal(parsePointQr(payload),code);
 for(const bad of [code,"SV-CRED:v1:"+code,"SV-POINT:v2:"+code,"https://example.org/"+code,"SV-POINT:v1:"+code+"/site"])assert.equal(parsePointQr(bad),null);
 const png=await patrolQrPng(code);
 const {data,info}=await sharp(Buffer.from(png.split(",")[1],"base64")).ensureAlpha().raw().toBuffer({resolveWithObject:true});
 assert.equal(info.width,384);assert.equal(jsQR(new Uint8ClampedArray(data),info.width,info.height)?.data,payload);
});
test("print renderer emits six labels per page and escapes untrusted text",async()=>{
 const rows=Array.from({length:LABELS_PER_PAGE+1},(_,i)=>({point_id:uuid(i+1),point_code:"P-"+(i+1),name:i===0?"<script>alert(1)</script> & \"Puerta\"":"Punto "+i,site_name:"<Sitio>",code:uuid(i+51),issued_at:"2026-12-20"}));
 const html=await renderPatrolLabelSheet(rows,uuid(999));
 assert.equal((html.match(/class="sheet"/g)||[]).length,2);assert.equal((html.match(/class="label"/g)||[]).length,7);
 assert.doesNotMatch(html,/<script>alert\(1\)<\/script>/);assert.match(html,/&lt;script&gt;alert\(1\)&lt;\/script&gt;/);assert.match(html,/&lt;Sitio&gt;/);
 assert.match(html,/size:A4 portrait/);assert.match(html,/download="P-1.png"/);assert.match(labelCsp,/script-src 'sha256-/);
 assert.ok(!html.includes("SV-POINT:v1:"+rows[0].code),"opaque QR appears only as image");
 await assert.rejects(renderPatrolLabelSheet([rows[0],rows[0]],uuid(999)));
});
