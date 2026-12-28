import { spawn } from "node:child_process";
import assert from "node:assert/strict";
import { once } from "node:events";
import { readdirSync } from "node:fs";
const port = 3109;
const origin = `http://127.0.0.1:${port}`;
const server = spawn(process.execPath,["node_modules/next/dist/bin/next","start","--hostname","127.0.0.1","--port",String(port)],{
  env:{...process.env,SUPABASE_URL:"",SUPABASE_PUBLISHABLE_KEY:"",GUARD_APP_ORIGIN:"",NEXT_TELEMETRY_DISABLED:"1"},
  stdio:["ignore","ignore","inherit"]
});
try {
  let page;
  for(let attempt=0;attempt<30;attempt++){
    if(server.exitCode!==null) throw new Error("Web server exited early");
    try { page=await fetch(origin,{signal:AbortSignal.timeout(1000)}); if(page.ok) break; }
    catch {}
    await new Promise(resolve=>setTimeout(resolve,250));
  }
  assert.ok(page?.ok,"Login page reachable");
  const body=await page.text();
  assert.match(body,/Iniciar sesión/);
  assert.match(body,/Entorno sin configurar/);
  assert.match(body,/disabled/);
  assert.match(page.headers.get("cache-control")??"",/no-store/);
  assert.equal(page.headers.get("referrer-policy"),"no-referrer");
  const protectedRoutes=["/client","/account/admin/client-access","/account","/account/monitoring","/account/monitoring/locations","/account/monitoring/statistics","/account/monitoring/coverage","/account/monitoring/coverage/calendar","/account/admin","/account/forms","/account/forms/distribution","/account/forms/responses","/account/forms/responses/detail","/account/supervisions","/account/supervisions/visits","/account/supervisions/findings","/account/supervisions/findings/detail","/account/equipment","/account/vehicles","/account/vehicles/reports","/account/automation","/account/integrations","/account/indicators","/account/indicators/reports","/account/goods","/account/goods/authorizations","/account/goods/history","/account/parcels","/account/parcels/custody","/account/parcels/history","/account/emergencies","/account/emergencies/coordination","/account/emergencies/history","/account/integrations/history?site=00000000-0000-4000-8000-000000000001&draft=00000000-0000-4000-8000-000000000002","/account/integrations/mappings?site=00000000-0000-4000-8000-000000000001&draft=00000000-0000-4000-8000-000000000002","/account/automation/history?site=00000000-0000-4000-8000-000000000001","/account/automation/results?site=00000000-0000-4000-8000-000000000001&rule=00000000-0000-4000-8000-000000000002","/account/communication","/account/communication/history","/account/communication/thread?site=00000000-0000-4000-8000-000000000001&channel=00000000-0000-4000-8000-000000000002","/account/panic-drills","/account/panic-drills/reports","/account/equipment/custody?asset=00000000-0000-4000-8000-000000000001","/account/equipment/maintenance?asset=00000000-0000-4000-8000-000000000001","/account/equipment/losses?asset=00000000-0000-4000-8000-000000000001","/account/audit","/account/personnel","/account/personnel/card","/account/personnel/verify","/account/shifts","/account/shifts/mine","/account/shifts/locations","/account/shifts/sync","/account/shifts/substitutions","/account/shifts/absences","/account/logbook","/account/visitors","/account/visitors/preregistration","/account/visitors/preregistration/invitations","/account/visitors/preregistration/reports","/account/incidents","/account/handovers","/account/instructions","/account/instructions/00000000-0000-4000-8000-000000000001","/account/patrols","/account/patrols/history","/account/patrols/runs","/account/patrols/runs/00000000-0000-4000-8000-000000000001","/account/patrols/verify","/account/patrols/print","/account/patrols/print/sheet","/staff","/guard","/guard/shifts","/guard/instructions","/guard/forms","/guard/logbook","/guard/visitors","/guard/vehicles","/guard/goods","/guard/parcels","/guard/emergencies","/guard/panic-drills","/guard/visitors/invitations","/guard/incidents","/guard/handovers","/guard/patrols","/guard/patrols/00000000-0000-4000-8000-000000000001"];
  // Every App Router page must have a probe; public confirmation and login are tested separately.
  const fixtureId="00000000-0000-4000-8000-000000000001";
  const discovered=readdirSync(new URL("../src/app/",import.meta.url),{recursive:true})
    .map(path=>path.replaceAll("\\","/")).filter(path=>path==="page.tsx"||path.endsWith("/page.tsx"))
    .map(path=>"/"+path.replace(/\/?page\.tsx$/,"").replaceAll("[id]",fixtureId));
  const probes=new Set(protectedRoutes.map(route=>new URL(route,origin).pathname));
  for(const route of discovered)if(!["/","/auth/confirm","/auth/recover","/auth/reset"].includes(route))assert.ok(probes.has(route),`Missing protected page smoke probe: ${route}`);
  for(const route of protectedRoutes){
    const protectedPage=await fetch(origin+route,{redirect:"manual"});
    assert.equal(protectedPage.status,307,route);
    assert.match(protectedPage.headers.get("location")??"",/status=config/);
    assert.match(protectedPage.headers.get("cache-control")??"",/no-store/);
  }
  const photo=await fetch(origin+"/api/personnel/photo");assert.equal(photo.status,503);assert.match(photo.headers.get("cache-control")??"",/no-store/);
  const manifest=await fetch(origin+"/guard-assets/manifest.webmanifest");
  assert.equal(manifest.status,200);
  const info=await manifest.json();
  assert.equal(info.start_url,"/guard");
  assert.equal(info.display,"standalone");
  assert.deepEqual(info.icons.map(icon=>icon.sizes),["192x192","512x512"]);
  for(const icon of info.icons){const response=await fetch(origin+icon.src);assert.equal(response.status,200);assert.match(response.headers.get("content-type")??"",/image\/png/);}
  const worker=await fetch(origin+"/guard-sw.js");assert.equal(worker.status,200);assert.match(worker.headers.get("cache-control")??"",/no-store/);
  const formExport=await fetch(origin+"/api/forms/export",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(formExport.status,403);
  const visitorExport=await fetch(origin+"/api/visitors/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(visitorExport.status,403);
  const drillExport=await fetch(origin+"/api/panic-drills/metrics",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(drillExport.status,403);assert.match(drillExport.headers.get("cache-control")??"",/no-store/);
  const indicatorExport=await fetch(origin+"/api/indicators/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(indicatorExport.status,403);assert.match(indicatorExport.headers.get("cache-control")??"",/no-store/);
  const indicatorInvalid=await fetch(origin+"/api/indicators/report",{method:"POST",headers:{origin}});assert.equal(indicatorInvalid.status,400);assert.match(indicatorInvalid.headers.get("cache-control")??"",/no-store/);
  const indicatorNoConfig=await fetch(origin+"/api/indicators/report?org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002&days=7",{method:"POST",headers:{origin}});assert.equal(indicatorNoConfig.status,503);assert.match(indicatorNoConfig.headers.get("cache-control")??"",/no-store/);
  const indicatorParams="org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002";
  for(const q of [indicatorParams+"&days=07",indicatorParams+"&days=7&days=30",indicatorParams+"&days=7&extra=1",indicatorParams+"&days=31",indicatorParams+"&days=7&org=00000000-0000-4000-8000-000000000001"]){
    const rejected=await fetch(origin+"/api/indicators/report?"+q,{method:"POST",headers:{origin}});
    assert.equal(rejected.status,400);assert.match(rejected.headers.get("cache-control")??"",/no-store/);assert.equal(rejected.headers.get("content-disposition"),null);
  }
  const indicatorCross=await fetch(origin+"/api/indicators/report?"+indicatorParams+"&days=7",{method:"POST",headers:{origin,"sec-fetch-site":"cross-site"}});assert.equal(indicatorCross.status,403);
  const indicatorGet=await fetch(origin+"/api/indicators/report?"+indicatorParams+"&days=7",{method:"GET",headers:{origin}});assert.equal(indicatorGet.status,405);assert.equal(indicatorGet.headers.get("content-disposition"),null);
  const goodsExport=await fetch(origin+"/api/goods/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(goodsExport.status,403);assert.match(goodsExport.headers.get("cache-control")??"",/no-store/);
  const goodsInvalid=await fetch(origin+"/api/goods/report",{method:"POST",headers:{origin}});assert.equal(goodsInvalid.status,400);assert.match(goodsInvalid.headers.get("cache-control")??"",/no-store/);
  const goodsNoConfig=await fetch(origin+"/api/goods/report?org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002&days=7",{method:"POST",headers:{origin}});assert.equal(goodsNoConfig.status,503);assert.match(goodsNoConfig.headers.get("cache-control")??"",/no-store/);
  const goodsParams="org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002";
  for(const q of [goodsParams+"&days=07",goodsParams+"&days=7&days=30",goodsParams+"&days=7&extra=1",goodsParams+"&days=31",goodsParams+"&days=7&org=00000000-0000-4000-8000-000000000001"]){
    const rejected=await fetch(origin+"/api/goods/report?"+q,{method:"POST",headers:{origin}});
    assert.equal(rejected.status,400);assert.match(rejected.headers.get("cache-control")??"",/no-store/);assert.equal(rejected.headers.get("content-disposition"),null);
  }
  const goodsCross=await fetch(origin+"/api/goods/report?"+goodsParams+"&days=7",{method:"POST",headers:{origin,"sec-fetch-site":"cross-site"}});assert.equal(goodsCross.status,403);
  const goodsGet=await fetch(origin+"/api/goods/report?"+goodsParams+"&days=7",{method:"GET",headers:{origin}});assert.equal(goodsGet.status,405);assert.equal(goodsGet.headers.get("content-disposition"),null);
  const parcelsExport=await fetch(origin+"/api/parcels/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(parcelsExport.status,403);assert.match(parcelsExport.headers.get("cache-control")??"",/no-store/);
  const parcelsInvalid=await fetch(origin+"/api/parcels/report",{method:"POST",headers:{origin}});assert.equal(parcelsInvalid.status,400);assert.match(parcelsInvalid.headers.get("cache-control")??"",/no-store/);
  const parcelsNoConfig=await fetch(origin+"/api/parcels/report?org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002&days=7",{method:"POST",headers:{origin}});assert.equal(parcelsNoConfig.status,503);assert.match(parcelsNoConfig.headers.get("cache-control")??"",/no-store/);
  const parcelsParams="org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002";
  for(const q of [parcelsParams+"&days=07",parcelsParams+"&days=7&days=30",parcelsParams+"&days=7&extra=1",parcelsParams+"&days=31",parcelsParams+"&days=7&org=00000000-0000-4000-8000-000000000001"]){
    const rejected=await fetch(origin+"/api/parcels/report?"+q,{method:"POST",headers:{origin}});
    assert.equal(rejected.status,400);assert.match(rejected.headers.get("cache-control")??"",/no-store/);assert.equal(rejected.headers.get("content-disposition"),null);
  }
  const parcelsCross=await fetch(origin+"/api/parcels/report?"+parcelsParams+"&days=7",{method:"POST",headers:{origin,"sec-fetch-site":"cross-site"}});assert.equal(parcelsCross.status,403);
  const parcelsGet=await fetch(origin+"/api/parcels/report?"+parcelsParams+"&days=7",{method:"GET",headers:{origin}});assert.equal(parcelsGet.status,405);assert.equal(parcelsGet.headers.get("content-disposition"),null);
  const emergenciesExport=await fetch(origin+"/api/emergencies/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(emergenciesExport.status,403);assert.match(emergenciesExport.headers.get("cache-control")??"",/no-store/);
  const emergenciesInvalid=await fetch(origin+"/api/emergencies/report",{method:"POST",headers:{origin}});assert.equal(emergenciesInvalid.status,400);assert.match(emergenciesInvalid.headers.get("cache-control")??"",/no-store/);
  const emergenciesNoConfig=await fetch(origin+"/api/emergencies/report?org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002&days=7",{method:"POST",headers:{origin}});assert.equal(emergenciesNoConfig.status,503);assert.match(emergenciesNoConfig.headers.get("cache-control")??"",/no-store/);
  const emergenciesParams="org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002";
  for(const q of [emergenciesParams+"&days=07",emergenciesParams+"&days=7&days=30",emergenciesParams+"&days=7&extra=1",emergenciesParams+"&days=31",emergenciesParams+"&days=7&org=00000000-0000-4000-8000-000000000001"]){
    const rejected=await fetch(origin+"/api/emergencies/report?"+q,{method:"POST",headers:{origin}});
    assert.equal(rejected.status,400);assert.match(rejected.headers.get("cache-control")??"",/no-store/);assert.equal(rejected.headers.get("content-disposition"),null);
  }
  const emergenciesCross=await fetch(origin+"/api/emergencies/report?"+emergenciesParams+"&days=7",{method:"POST",headers:{origin,"sec-fetch-site":"cross-site"}});assert.equal(emergenciesCross.status,403);
  const emergenciesGet=await fetch(origin+"/api/emergencies/report?"+emergenciesParams+"&days=7",{method:"GET",headers:{origin}});assert.equal(emergenciesGet.status,405);assert.equal(emergenciesGet.headers.get("content-disposition"),null);
  const vehicleExport=await fetch(origin+"/api/vehicles/report",{method:"POST",headers:{origin:"https://untrusted.example"}});assert.equal(vehicleExport.status,403);
  const wrongOrigin=await fetch(origin+"/api/guard/sync",{method:"POST",headers:{origin:"https://untrusted.example","content-type":"application/json"},body:"{}"});
  assert.equal(wrongOrigin.status,403);
  const attendanceWrong=await fetch(origin+"/api/guard/attendance",{method:"POST",headers:{origin:"https://untrusted.example","content-type":"application/json"},body:"{}"});assert.equal(attendanceWrong.status,403);
  const attendanceNoConfig=await fetch(origin+"/api/guard/attendance",{method:"POST",headers:{origin,"content-type":"application/json"},body:"{}"});assert.equal(attendanceNoConfig.status,503);assert.match(attendanceNoConfig.headers.get("cache-control")??"",/no-store/);
  const patrolWrong=await fetch(origin+"/api/guard/patrol",{method:"POST",headers:{origin:"https://untrusted.example","content-type":"application/json"},body:"{}"});assert.equal(patrolWrong.status,403);
  const patrolWrongType=await fetch(origin+"/api/guard/patrol",{method:"POST",headers:{origin,"content-type":"text/plain"},body:"{}"});assert.equal(patrolWrongType.status,403);
  const patrolNoConfig=await fetch(origin+"/api/guard/patrol",{method:"POST",headers:{origin,"content-type":"application/json"},body:"{}"});assert.equal(patrolNoConfig.status,503);assert.match(patrolNoConfig.headers.get("cache-control")??"",/no-store/);
  for(const [route,contentType] of [["/api/forms/evidence","image/jpeg"],["/api/supervision/evidence","image/jpeg"],["/api/guard/patrol-evidence","image/jpeg"],["/api/guard/handover-photo","image/jpeg"],["/api/guard/handover-signature","text/plain"],["/api/guard/handover-master","application/json"],["/api/guard/patrol-report","application/json"]]){
    const wrong=await fetch(origin+route,{method:"POST",headers:{origin:"https://untrusted.example","content-type":contentType},body:"{}"});assert.equal(wrong.status,403);
    const missing=await fetch(origin+route,{method:"POST",headers:{origin,"content-type":contentType},body:"{}"});assert.equal(missing.status,503);assert.match(missing.headers.get("cache-control")??"",/no-store/);
  }
  const instructionOrigin=await fetch(origin+"/api/guard/instructions",{method:"POST",headers:{origin:"https://untrusted.example","content-type":"application/json"},body:"{}"});assert.equal(instructionOrigin.status,403);
  const instructionType=await fetch(origin+"/api/guard/instructions",{method:"POST",headers:{origin,"content-type":"text/plain"},body:"{}"});assert.equal(instructionType.status,403);
  const instructionConfig=await fetch(origin+"/api/guard/instructions",{method:"POST",headers:{origin,"content-type":"application/json"},body:"{}"});assert.equal(instructionConfig.status,503);assert.match(instructionConfig.headers.get("cache-control")??"",/no-store/);
  const noMaster=await fetch(origin+"/api/guard/handover-master?org=00000000-0000-4000-8000-000000000001&handover=00000000-0000-4000-8000-000000000002");assert.equal(noMaster.status,503);assert.match(noMaster.headers.get("cache-control")??"",/no-store/);
  const noHandoverPhoto=await fetch(origin+"/api/guard/handover-photo?org=00000000-0000-4000-8000-000000000001&handover=00000000-0000-4000-8000-000000000002&side=outgoing&own=true");assert.equal(noHandoverPhoto.status,503);assert.match(noHandoverPhoto.headers.get("cache-control")??"",/no-store/);
  const noSupervisionPhoto=await fetch(origin+"/api/supervision/evidence?org=00000000-0000-4000-8000-000000000001&site=00000000-0000-4000-8000-000000000002&finding=00000000-0000-4000-8000-000000000003&photo=00000000-0000-4000-8000-000000000004");assert.equal(noSupervisionPhoto.status,503);assert.match(noSupervisionPhoto.headers.get("cache-control")??"",/no-store/);
  const noReport=await fetch(origin+"/api/guard/patrol-report?org=00000000-0000-4000-8000-000000000001&run=00000000-0000-4000-8000-000000000002&own=true");assert.equal(noReport.status,503);
  const noConfig=await fetch(origin+"/api/guard/sync",{method:"POST",headers:{origin,"content-type":"application/json"},body:"{}"});
  assert.equal(noConfig.status,503);assert.match(noConfig.headers.get("cache-control")??"",/no-store/);
  const confirm=await fetch(origin+"/auth/confirm?token_hash=example_hash&type=email");
  assert.equal(confirm.status,200);
  assert.match(await confirm.text(),/Confirmar mi correo/);
  assert.match(page.headers.get("content-security-policy")??"",/default-src 'self'/);
  const recover=await fetch(origin+"/auth/recover");
  assert.equal(recover.status,200);assert.match(await recover.text(),/Recuperar contraseña/);
  assert.match(recover.headers.get("cache-control")??"",/no-store/);
  const reset=await fetch(origin+"/auth/reset?token_hash=example_hash&type=recovery");
  assert.equal(reset.status,200);assert.match(await reset.text(),/Guardar contraseña/);
  const badReset=await fetch(origin+"/auth/reset?token_hash=example_hash&type=email");
  assert.doesNotMatch(await badReset.text(),/Guardar contraseña/);
  const missing=await fetch(origin+"/no-existe");
  assert.equal(missing.status,404);assert.match(await missing.text(),/Página no encontrada/);
  console.log("PASS web smoke: login, protected account/admin/audit/staff/guard, manifest, API origin, confirmation and privacy headers");
} finally {
  if(server.exitCode===null){server.kill();await once(server,"exit");}
}
