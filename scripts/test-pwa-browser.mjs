import {chromium} from "playwright";
import {spawn} from "node:child_process";
import {once} from "node:events";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {renderPatrolLabelSheet,labelCsp,patrolQrPng} from "../src/patrol-labels.mjs";
const port=3110,origin=`http://127.0.0.1:${port}`;
const server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","--hostname","127.0.0.1","--port",String(port)],{
 env:{...process.env,SUPABASE_URL:"",SUPABASE_PUBLISHABLE_KEY:"",GUARD_APP_ORIGIN:"",NEXT_TELEMETRY_DISABLED:"1"},stdio:["ignore","ignore","inherit"]
});
let browser;
const modules=await Promise.all(["access","identity","guard-queue","attendance","attendance-queue","patrol","patrol-execution","patrol-evidence","patrol-queue"].map(name=>readFile(new URL("../src/"+name+".mjs",import.meta.url),"utf8")));
// Run the actual queue module (not a mock) against browser IndexedDB. Blob URLs keep
// this fixture out of the deployed public assets and do not bypass guard authentication.
async function exerciseQueue(page,phase){
 return page.evaluate(async ({modules,phase})=>{
   const urls=[];
   const moduleUrl=source=>{const url=URL.createObjectURL(new Blob([source],{type:"text/javascript"}));urls.push(url);return url;};
   try{
     const access=moduleUrl(modules[0]),identity=moduleUrl(modules[1].replace("./access.mjs",access));
     const {createGuardQueue,makeScope,syncGuardQueue}=await import(moduleUrl(modules[2].replace("./identity.mjs",identity)));
     const queue=createGuardQueue(indexedDB,"sv-guard-browser-test"),a="00000000-0000-4000-8000-000000000001",b="00000000-0000-4000-8000-000000000002",c="00000000-0000-4000-8000-000000000003";
     const scope=makeScope(a,b),other=makeScope(c,b),time="2026-12-20T22:00:00.000Z";
     if(phase==="write"){
       await queue.enqueue(scope,{capturedAt:time});
       await queue.enqueue(other,{capturedAt:time});
       const failed=await syncGuardQueue(queue,scope,async()=>{throw Error("offline");});
       return {count:(await queue.list(scope)).length,other:(await queue.list(other)).length,reason:failed.reason};
     }
     if(phase==="read")return {count:(await queue.list(scope)).length,other:(await queue.list(other)).length};
     const confirmed=await syncGuardQueue(queue,scope,async p=>({ok:true,receipt:{id:p.id,userId:p.userId,organizationId:p.organizationId,receivedAt:time}}));
     return {count:(await queue.list(scope)).length,other:(await queue.list(other)).length,confirmed:confirmed.confirmed};
   } finally {for(const url of urls)URL.revokeObjectURL(url);}
 },{modules,phase});
}
async function exerciseAttendanceQueue(page,phase){
 return page.evaluate(async ({modules,phase})=>{
  const urls=[];
  const moduleUrl=source=>{const url=URL.createObjectURL(new Blob([source],{type:"text/javascript"}));urls.push(url);return url;};
  try{
   const access=moduleUrl(modules[0]),identity=moduleUrl(modules[1].replace("./access.mjs",access)),guard=moduleUrl(modules[2].replace("./identity.mjs",identity)),attendance=moduleUrl(modules[3]);
   const {makeScope}=await import(guard);
   const {createAttendanceQueue,syncAttendanceQueue}=await import(moduleUrl(modules[4].replace("./identity.mjs",identity).replace("./guard-queue.mjs",guard).replace("./attendance.mjs",attendance)));
   const q=createAttendanceQueue(indexedDB,"sv-attendance-browser-test");
   const scope=makeScope("00000000-0000-4000-8000-000000000021","00000000-0000-4000-8000-000000000022"),other=makeScope(scope.userId,"00000000-0000-4000-8000-000000000023"),shiftId="00000000-0000-4000-8000-000000000024",capturedAt="2026-12-20T22:00:00.000Z";
   const counts=async()=>({count:(await q.list(scope)).length,other:(await q.list(other)).length});
   if(phase==="write"){
    await q.enqueue(scope,{shiftId,kind:"in",capturedAt});
    await q.enqueue(scope,{shiftId,kind:"out",capturedAt});
    await q.enqueue(other,{shiftId,kind:"in",capturedAt});
    const result=await syncAttendanceQueue(q,scope,async()=>{throw Error("offline");});
    return {...await counts(),reason:result.reason};
   }
   if(phase==="read")return counts();
   const statuses=[];
   const result=await syncAttendanceQueue(q,scope,async p=>({ok:true,receipt:{...p,receivedAt:capturedAt,status:p.kind==="in"?"pending_review":"conflict",reason:p.kind==="in"?"offline":"entry_required",eventId:null}}),()=>true,r=>statuses.push(r.status));
   return {...await counts(),acknowledged:result.acknowledged,statuses};
  }finally{for(const url of urls)URL.revokeObjectURL(url);}
 },{modules,phase});
}
async function exercisePatrolQueue(page,phase){
 return page.evaluate(async ({modules,phase})=>{
  const urls=[];const urlFor=s=>{const u=URL.createObjectURL(new Blob([s],{type:"text/javascript"}));urls.push(u);return u;};
  const id=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0"),time="2026-12-20T22:00:00.000Z";
  try{
   const access=urlFor(modules[0]),identity=urlFor(modules[1].replace("./access.mjs",access)),guard=urlFor(modules[2].replace("./identity.mjs",identity)),attendance=urlFor(modules[3]),patrol=urlFor(modules[5].replace("./identity.mjs",identity)),execution=urlFor(modules[6].replace("./identity.mjs",identity).replace("./attendance.mjs",attendance).replace("./guard-queue.mjs",guard).replace("./patrol.mjs",patrol)),evidence=urlFor(modules[7].replace("./identity.mjs",identity));
   const {makeScope}=await import(guard),{paintMaskedImage}=await import(evidence);
   const {createPatrolQueue,operationItem,photoItem,syncPatrolQueue}=await import(urlFor(modules[8].replace("./guard-queue.mjs",guard).replace("./patrol-execution.mjs",execution).replace("./identity.mjs",identity).replace("./patrol-evidence.mjs",evidence)));
   const q=createPatrolQueue(indexedDB,"sv-patrol-browser-test"),scope=makeScope(id(31),id(32)),other=makeScope(id(31),id(33)),runId=id(34),op=(kind,n,extra,s=scope)=>operationItem({kind,id:id(n),userId:s.userId,organizationId:s.organizationId,runId,...extra},true,time);
   if(phase==="write"){
    await q.enqueue(scope,op("visit",35,{position:1,qr:"SV-POINT:v1:"+id(39),sample:null}));
    const source=document.createElement("canvas");source.width=100;source.height=100;const ctx=source.getContext("2d");ctx.fillStyle="#f00";ctx.fillRect(0,0,100,100);
    const cv=document.createElement("canvas");paintMaskedImage(cv,source,[{x:.2,y:.2,w:.6,h:.6}]);
    const blob=await new Promise(res=>cv.toBlob(res,"image/jpeg",.85));
    await q.enqueue(scope,photoItem(scope,runId,1,1,blob,id(36),time));await q.enqueue(scope,op("finish",37,{complete:true}));
    await q.enqueue(other,op("visit",38,{position:1,qr:"SV-POINT:v1:"+id(39),sample:null},other));
    const failed=await syncPatrolQueue(q,scope,async()=>{throw Error("offline");});return {count:(await q.list(scope)).length,other:(await q.list(other)).length,reason:failed.reason};
   }
   if(phase==="read"){
    const rows=await q.list(scope),photo=rows[1].item.blob,bmp=await createImageBitmap(photo),cv=document.createElement("canvas");cv.width=bmp.width;cv.height=bmp.height;const ctx=cv.getContext("2d");ctx.drawImage(bmp,0,0);bmp.close();
    return {count:rows.length,other:(await q.list(other)).length,masked:Array.from(ctx.getImageData(50,50,1,1).data).slice(0,3).every(x=>x<8)};
   }
   const order=[];
   const r=await syncPatrolQueue(q,scope,async v=>{
    order.push(v.type==="operation"?v.operation.kind:v.type);
    const base={userId:v.userId,organizationId:v.organizationId};
    if(v.type==="photo")return {ok:true,receipt:{...base,run_id:v.runId,position:v.position,request_id:v.id,sha256:"a".repeat(64)}};
    if(v.type==="report")return {ok:true,receipt:{...base,run_id:v.runId,sha256:"b".repeat(64),size_bytes:100,image_count:1,generated_at:time}};
    return {ok:true,receipt:{...v.operation,runId:v.runId,...(v.operation.kind==="visit"?{visitId:id(99),recordedAt:time,capturedAt:v.capturedAt,captureSource:"deferred",locationStatus:"missing"}:{status:"completed"})}};
   });
   return {count:(await q.list(scope)).length,other:(await q.list(other)).length,acknowledged:r.acknowledged,order};
  }finally{for(const u of urls)URL.revokeObjectURL(u);}
 },{modules,phase});
}
try{
 let ready=false;
 for(let n=0;n<40;n++){
  if(server.exitCode!==null)throw new Error("Next exited");
  try{if((await fetch(origin,{signal:AbortSignal.timeout(1000)})).ok){ready=true;break;}}catch{}
  await new Promise(resolve=>setTimeout(resolve,250));
 }
 assert.ok(ready,"Next server ready");
 browser=await chromium.launch({headless:true,...(process.env.CHROMIUM_PATH?{executablePath:process.env.CHROMIUM_PATH}:{}),args:["--no-sandbox"]});
  // The CSP stays enforced here: any violation while loading or using public pages fails the test.
 const strict=await browser.newContext();
 const strictPage=await strict.newPage();
 const violations=[];
 strictPage.on("console",message=>{if(/Content Security Policy/i.test(message.text()))violations.push(message.text());});
 for(const route of ["/","/auth/recover","/auth/reset?token_hash=example_hash&type=recovery","/auth/confirm?token_hash=example_hash&type=email","/no-existe"]){
  await strictPage.goto(origin+route,{waitUntil:"networkidle"});
 }
 await strictPage.goto(origin);
 await strictPage.evaluate(async()=>{await navigator.serviceWorker.register("/guard-sw.js",{scope:"/guard"});});
 assert.deepEqual(violations,[]);
 await strict.close();
 console.log("PASS CSP: public pages and service worker load without violations");
 // This context injects test modules from blob: URLs, which the application CSP rightly forbids.
 const context=await browser.newContext({bypassCSP:true,geolocation:{latitude:32.5,longitude:-117,accuracy:12},permissions:["geolocation"]});
 const page=await context.newPage();
 await page.goto(origin);
 // Public UI: verify actual rendered semantics and keyboard interaction at mobile and desktop widths.
 for(const width of [320,768,1280]){
  await page.setViewportSize({width,height:800});
  await page.goto(origin);
  assert.equal(await page.locator("html").getAttribute("lang"),"es-MX");
  assert.equal(await page.getByRole("main").count(),1);
  assert.equal(await page.getByRole("heading",{level:1}).count(),1);
  assert.ok(await page.getByRole("heading",{name:"Iniciar sesión"}).isVisible());
  const login=page.locator("form").first();
  assert.ok(await login.getByLabel("Correo electrónico").isDisabled());
  assert.ok(await login.getByLabel("Contraseña").isDisabled());
  assert.ok(await login.getByRole("button",{name:"Entrar",exact:true}).isDisabled());
  assert.ok(await page.getByRole("status").isVisible());
  const summary=page.locator("summary");
  await summary.focus(); await summary.press("Enter");
  assert.equal(await page.locator("details").getAttribute("open"),"");
  assert.ok(await page.getByRole("button",{name:"Crear cuenta"}).isVisible());
  assert.ok(await page.getByRole("button",{name:"Crear cuenta"}).isDisabled());
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+1),`Horizontal overflow at ${width}px`);
  await summary.press("Enter");
  assert.equal(await page.locator("details").getAttribute("open"),null);
 }
 await page.setViewportSize({width:1280,height:800});
 console.log("PASS public UI: responsive login, labels, status, configuration disabled and keyboard signup disclosure");
 const attendanceSource=await readFile(new URL("../src/attendance.mjs",import.meta.url),"utf8");
 const sample=await page.evaluate(async source=>{
   const url=URL.createObjectURL(new Blob([source],{type:"text/javascript"}));
   try{const {captureAttendanceLocation}=await import(url);return await captureAttendanceLocation(navigator.geolocation);}
   finally{URL.revokeObjectURL(url);}
 },attendanceSource);
 assert.deepEqual(sample,{latitude:32.5,longitude:-117,accuracy:12});

 // The authenticated guard screen is not available without Supabase; install the actual worker
 // explicitly in this test context, without weakening the production route authorization.
 await page.evaluate(async()=>{await navigator.serviceWorker.register("/guard-sw.js",{scope:"/guard"});});
 await page.waitForFunction(async()=>Boolean((await navigator.serviceWorker.getRegistration("/guard"))?.active),{},{timeout:15000});
 await page.goto(origin+"/guard");assert.match(page.url(),/status=config/);
 const cached=await page.evaluate(async()=>{
  const cache=await caches.open("sv-guard-shell-v4");
  return (await cache.keys()).map(req=>new URL(req.url).pathname).sort();
 });
 assert.deepEqual(cached,["/guard-assets/icon-192.png","/guard-assets/icon-512.png","/guard-assets/manifest.webmanifest","/guard-assets/offline.css","/guard-assets/offline.html"].sort());
 await context.setOffline(true);
 const offline=await context.newPage();
 await offline.goto(origin+"/guard",{waitUntil:"load"});
 assert.match(await offline.locator("h1").innerText(),/Conéctate para continuar/);
 assert.equal(await offline.locator("img").evaluate(img=>img.complete&&img.naturalWidth===192),true);
 assert.deepEqual(await exerciseQueue(offline,"write"),{count:1,other:1,reason:"network"});
 await offline.reload();
 assert.deepEqual(await exerciseQueue(offline,"read"),{count:1,other:1});
 await assert.rejects(offline.goto(origin+"/account",{waitUntil:"domcontentloaded",timeout:5000}));
 const shiftsOffline=await context.newPage();
 await shiftsOffline.goto(origin+"/guard/shifts?from=2026-12-20&to=2026-12-21",{waitUntil:"load"});
 assert.match(await shiftsOffline.locator("h1").innerText(),/Conéctate para continuar/);
 assert.deepEqual(await exerciseAttendanceQueue(shiftsOffline,"write"),{count:2,other:1,reason:"network"});
 await shiftsOffline.reload();
 assert.deepEqual(await exerciseAttendanceQueue(shiftsOffline,"read"),{count:2,other:1});
 await shiftsOffline.close();
 const patrolOffline=await context.newPage();
 await patrolOffline.goto(origin+"/guard/patrols/00000000-0000-4000-8000-000000000001",{waitUntil:"load"});
 assert.match(await patrolOffline.locator("h1").innerText(),/Conéctate para continuar/);
 assert.deepEqual(await exercisePatrolQueue(patrolOffline,"write"),{count:4,other:1,reason:"network"});
 await patrolOffline.reload();
 assert.deepEqual(await exercisePatrolQueue(patrolOffline,"read"),{count:4,other:1,masked:true});
 await patrolOffline.close();
 const instructionsOffline=await context.newPage();
 await instructionsOffline.goto(origin+"/guard/instructions?page=2",{waitUntil:"load"});
 assert.match(await instructionsOffline.locator("h1").innerText(),/Conéctate para continuar/);
 assert.match(await instructionsOffline.locator("main").innerText(),/consignas vigentes y sus confirmaciones requieren conexión/);
 await instructionsOffline.close();
 for(const route of ["/guard/logbook","/guard/visitors","/guard/incidents","/guard/handovers"]){const privateOffline=await context.newPage();await privateOffline.goto(origin+route,{waitUntil:"load"});assert.match(await privateOffline.locator("h1").innerText(),/Conéctate para continuar/);await privateOffline.close();}
 await context.setOffline(false);
 await offline.goto(origin+"/guard/instructions");assert.match(offline.url(),/status=config/);
 await offline.goto(origin+"/guard");assert.match(offline.url(),/status=config/);
 assert.deepEqual(await exerciseQueue(offline,"confirm"),{count:0,other:1,confirmed:1});
 assert.deepEqual(await exerciseAttendanceQueue(offline,"confirm"),{count:0,other:1,acknowledged:2,statuses:["pending_review","conflict"]});
 assert.deepEqual(await exercisePatrolQueue(offline,"confirm"),{count:0,other:1,acknowledged:4,order:["visit","photo","finish","report"]});
 console.log("PASS Chromium patrol queue: masked JPEG persisted across reload; scoped ordered replay and PDF job");
 // Exercise the production renderer on a synthetic fixture, including the CSP-authorized print action.
 const printPage=await context.newPage();
 const uuid=n=>"00000000-0000-4000-8000-"+String(n).padStart(12,"0");
 const labels=Array.from({length:7},(_,i)=>({point_id:uuid(i+1),point_code:i===0?"P"+"X".repeat(31):"P-"+(i+1),name:i===0?"L".repeat(100):"Punto "+(i+1),site_name:"Instalación ficticia",code:uuid(i+51)}));
 const html=await renderPatrolLabelSheet(labels,uuid(999));
 const fixtureUrl=origin+"/__synthetic-qr-label-test";
 await printPage.route(fixtureUrl,route=>route.fulfill({status:200,contentType:"text/html; charset=utf-8",headers:{"Content-Security-Policy":labelCsp},body:html}));
 await printPage.goto(fixtureUrl);
 await printPage.waitForFunction(()=>Array.from(document.querySelectorAll(".qr")).every(img=>img.complete&&img.naturalWidth===384));
 assert.equal(await printPage.locator(".label").count(),7);
 await printPage.evaluate(()=>{window.print=()=>{window.__printCalled=true;};});
 await printPage.locator("#print").click();
 assert.equal(await printPage.evaluate(()=>window.__printCalled),true);
 await printPage.emulateMedia({media:"print"});
 assert.ok(await printPage.locator(".label").evaluateAll(labels=>labels.every(label=>{
  const box=label.getBoundingClientRect();
  return Array.from(label.children).filter(child=>getComputedStyle(child).display!=="none").every(child=>{
   const r=child.getBoundingClientRect();
   return r.top>=box.top-1&&r.bottom<=box.bottom+1&&r.left>=box.left-1&&r.right<=box.right+1;
  });
 })),"label content fits even with maximum-length point names and codes");
 const pdf=await printPage.pdf({preferCSSPageSize:true,printBackground:true});
 assert.match(pdf.toString("latin1",0,8),/^%PDF/);
 assert.equal((pdf.toString("latin1").match(/\/Type\s*\/Page\b/g)||[]).length,2,"exactly two A4 sheets");
 // Run the actual image decoder in Chromium using a generated QR and the packaged jsQR
 // decoder on a separate, synthetic document. No real camera or protected account is used.
 const scannerPage=await context.newPage();
 const scannerUrl=origin+"/__synthetic-patrol-scan-test";
 await scannerPage.route(scannerUrl,route=>route.fulfill({status:200,contentType:"text/html",body:"<!doctype html><title>Scanner fixture</title>"}));
 await scannerPage.goto(scannerUrl);
 await scannerPage.addScriptTag({content:await readFile(new URL("../node_modules/jsqr/dist/jsQR.js",import.meta.url),"utf8")});
 const scannerSource=await readFile(new URL("../src/patrol-scanner.mjs",import.meta.url),"utf8");
 const png=await patrolQrPng(uuid(51));
 const decoded=await scannerPage.evaluate(async({scannerSource,png})=>{
  const url=URL.createObjectURL(new Blob([scannerSource],{type:"text/javascript"}));
  try{
   const {decodePatrolImage}=await import(url);
   const image=await (await fetch(png)).blob();
   return {value:await decodePatrolImage(new File([image],"point.png",{type:"image/png"}),window.jsQR),invalid:await decodePatrolImage(new File(["not an image"],"bad.png",{type:"image/png"}),window.jsQR)};
  }finally{URL.revokeObjectURL(url);}
 },{scannerSource,png});
 assert.deepEqual(decoded,{value:"SV-POINT:v1:"+uuid(51),invalid:null});
 // Exercise the same irreversible rectangle painter used by the operator in a real canvas.
 const evidenceSource=await readFile(new URL("../src/patrol-evidence.mjs",import.meta.url),"utf8");
 const mask=await scannerPage.evaluate(async({evidenceSource,accessSource,identitySource})=>{
  const urls=[];const moduleUrl=s=>{const u=URL.createObjectURL(new Blob([s],{type:"text/javascript"}));urls.push(u);return u;};
  try{
   const access=moduleUrl(accessSource),identity=moduleUrl(identitySource.replace("./access.mjs",access));
   const {paintMaskedImage,rectFromDrag}=await import(moduleUrl(evidenceSource.replace("./identity.mjs",identity)));
   const original=document.createElement("canvas");original.width=100;original.height=100;const c=original.getContext("2d");c.fillStyle="#ff0000";c.fillRect(0,0,100,100);
   const output=document.createElement("canvas");paintMaskedImage(output,original,[rectFromDrag({x:.2,y:.2},{x:.8,y:.8})]);
   const blob=await new Promise(resolve=>output.toBlob(resolve,"image/jpeg",.95));
   const bitmap=await createImageBitmap(blob);const flattened=document.createElement("canvas");flattened.width=100;flattened.height=100;const ctx=flattened.getContext("2d");ctx.drawImage(bitmap,0,0);bitmap.close();
   return {inside:Array.from(ctx.getImageData(50,50,1,1).data),outside:Array.from(ctx.getImageData(5,5,1,1).data),source:Array.from(c.getImageData(50,50,1,1).data)};
  }finally{for(const u of urls)URL.revokeObjectURL(u);}
 },{evidenceSource,accessSource:modules[0],identitySource:modules[1]});
 assert.ok(mask.inside.slice(0,3).every(x=>x<8),"masked pixels baked into JPEG");
 assert.ok(mask.outside[0]>245&&mask.outside[1]<8&&mask.source[0]===255);
 console.log("PASS Chromium evidence masking: exported JPEG permanently contains black pixels");
 await scannerPage.close();
 console.log("PASS Chromium patrol scanner: real generated QR decoded locally; invalid image rejected");
 await printPage.close();
 console.log("PASS Chromium QR labels: seven real QR images, CSP print action, maximum-length labels, two-page A4 PDF");
 await context.close();
 console.log("PASS Chromium PWA: one-shot geolocation, attendance queue reload/replay/scope, offline fallback, worker install, public-only cache, offline navigation, real IndexedDB persistence and scoped receipt simulation, protected online redirect");
}finally{
 if(browser)await browser.close();
 if(server.exitCode===null){server.kill();await once(server,"exit");}
}
