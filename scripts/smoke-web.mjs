import { spawn } from "node:child_process";
import assert from "node:assert/strict";
import { once } from "node:events";
const port = 3109;
const origin = `http://127.0.0.1:${port}`;
const server = spawn(process.execPath,["node_modules/next/dist/bin/next","start","--hostname","127.0.0.1","--port",String(port)],{
  env:{...process.env,SUPABASE_URL:"",SUPABASE_PUBLISHABLE_KEY:"",NEXT_TELEMETRY_DISABLED:"1"},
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
  for(const route of ["/account","/account/admin","/account/audit","/staff"]){
    const protectedPage=await fetch(origin+route,{redirect:"manual"});
    assert.equal(protectedPage.status,307,route);
    assert.match(protectedPage.headers.get("location")??"",/status=config/);
    assert.match(protectedPage.headers.get("cache-control")??"",/no-store/);
  }
  const confirm=await fetch(origin+"/auth/confirm?token_hash=example_hash&type=email");
  assert.equal(confirm.status,200);
  assert.match(await confirm.text(),/Confirmar mi correo/);
  console.log("PASS web smoke: login, protected account/admin/audit/staff, confirmation and privacy headers");
} finally {
  if(server.exitCode===null){server.kill();await once(server,"exit");}
}
