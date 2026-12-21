import {test} from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {runInNewContext} from "node:vm";
const source=await readFile(new URL("../public/guard-sw.js",import.meta.url),"utf8");
const origin="https://security.example.test";
const allowlist=["/guard-assets/offline.html","/guard-assets/offline.css","/guard-assets/manifest.webmanifest","/guard-assets/icon-192.png","/guard-assets/icon-512.png"];
function harness(){
 const handlers={},groups=new Map(),fetched=[];let network=async req=>new Response("public:"+req);let claimed=false,skipped=false;
 const caches={
  async open(name){if(!groups.has(name))groups.set(name,new Map());const group=groups.get(name);return {
    async put(key,value){group.set(key,value);},async match(key){return group.get(key)?.clone();}
  };},
  async keys(){return [...groups.keys()];},async delete(name){return groups.delete(name);}
 };
 runInNewContext(source,{URL,Response,caches,fetch:async (request,options)=>{fetched.push([request,options]);return network(request,options);},
  self:{location:{origin},addEventListener:(name,handler)=>handlers[name]=handler,skipWaiting:async()=>{skipped=true;},clients:{claim:async()=>{claimed=true;}}}});
 return {groups,fetched,caches,setNetwork(fn){network=fn;},get claimed(){return claimed;},get skipped(){return skipped;},
  async lifecycle(name){let task;handlers[name]({waitUntil(value){task=value;}});await task;},
  async request(path,mode="navigate",method="GET"){let result;handlers.fetch({request:{url:new URL(path,origin).href,mode,method},respondWith(value){result=value;}});return result?await result:null;}
 };
}
test("worker precarga exclusivamente recursos públicos y elimina solo versiones propias",async()=>{
 const h=harness();await h.caches.open("sv-guard-shell-old");await h.caches.open("sv-guard-shell-v1");await h.caches.open("sv-guard-shell-v2");await h.caches.open("sv-guard-shell-v3");await h.caches.open("unrelated");
 await h.lifecycle("install");assert.equal(h.skipped,true);
 assert.deepEqual([...h.groups.get("sv-guard-shell-v4").keys()].sort(),allowlist.sort());
 assert.ok(h.fetched.every(([,options])=>options.credentials==="omit"));
 await h.lifecycle("activate");assert.equal(h.claimed,true);
 assert.equal(h.groups.has("sv-guard-shell-old"),false);assert.equal(h.groups.has("sv-guard-shell-v1"),false);assert.equal(h.groups.has("sv-guard-shell-v2"),false);assert.equal(h.groups.has("sv-guard-shell-v3"),false);assert.equal(h.groups.has("unrelated"),true);
});
test("guard nav respeta HTTP y solo utiliza fallback si falla la red",async()=>{
 const h=harness();await h.lifecycle("install");
 h.setNetwork(async()=>new Response("Unauthorized",{status:403}));
 assert.equal((await h.request("/guard")).status,403);
 assert.equal((await h.request("/guard/shifts")).status,403);
 assert.equal((await h.request("/guard/patrols")).status,403);
 assert.equal((await h.request("/guard/instructions")).status,403);
 assert.equal((await h.request("/guard/logbook")).status,403);
 assert.equal((await h.request("/guard/visitors")).status,403);
 assert.equal((await h.request("/guard/incidents")).status,403);
 assert.equal((await h.request("/guard/handovers")).status,403);
 assert.equal((await h.request("/guard/patrols/00000000-0000-4000-8000-000000000001")).status,403);
 h.setNetwork(async()=>{throw new Error("offline");});
 assert.match(await (await h.request("/guard")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/shifts?from=2026-12-20&to=2026-12-21")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/patrols")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/instructions?page=2")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/logbook?page=2")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/visitors?page=2")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/incidents?page=2")).text(),/public:.*offline.html/);
 assert.match(await (await h.request("/guard/handovers?page=2")).text(),/public:.*offline.html/);
 assert.equal((await h.request("/api/guard/instructions","cors","POST")),null);
 assert.match(await (await h.request("/guard/patrols/00000000-0000-4000-8000-000000000001")).text(),/public:.*offline.html/);
 assert.equal((await h.request("/guard/patrols/private")),null);
 assert.equal((await h.request("/guard/private")),null);
 assert.equal((await h.request("/api/guard/patrol","cors","POST")),null);
 assert.match(await (await h.request("/guard-assets/offline.css","cors")).text(),/offline.css/);
 assert.equal((await h.request("/account")),null);assert.equal((await h.request("/staff")),null);
 assert.equal((await h.request("/api/guard/sync","cors","POST")),null);
 assert.equal((await h.request("/api/guard/sync","cors","GET")),null);
 assert.equal((await h.request("/_next/static/private.js","cors")),null);
 assert.equal((await h.request("https://other.example.test/guard")),null);
 assert.equal(h.groups.get("sv-guard-shell-v4").size,5);
});
test("worker no completa instalación si una pieza pública redirige o falla",async()=>{
 const h=harness();h.setNetwork(async()=>new Response("Not found",{status:404}));
 await assert.rejects(h.lifecycle("install"),/unavailable/);
 assert.equal(h.skipped,false);
});
