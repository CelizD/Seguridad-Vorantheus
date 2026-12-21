// Deliberately cache only public, versioned shell assets. Never cache authenticated pages, API responses or Next RSC/chunks.
const PREFIX="sv-guard-shell-";
const CACHE=PREFIX+"v4";
const OFFLINE="/guard-assets/offline.html";
const ASSETS=new Set([OFFLINE,"/guard-assets/offline.css","/guard-assets/manifest.webmanifest","/guard-assets/icon-192.png","/guard-assets/icon-512.png"]);
self.addEventListener("install",event=>{
  event.waitUntil((async()=>{
    const cache=await caches.open(CACHE);
    for(const path of ASSETS){
      const response=await fetch(path,{credentials:"omit",cache:"reload",redirect:"error"});
      if(!response.ok||response.redirected)throw new Error("Public guard shell unavailable");
      await cache.put(path,response);
    }
    await self.skipWaiting();
  })());
});
self.addEventListener("activate",event=>{
  event.waitUntil((async()=>{
    for(const name of await caches.keys())if(name.startsWith(PREFIX)&&name!==CACHE)await caches.delete(name);
    await self.clients.claim();
  })());
});
self.addEventListener("fetch",event=>{
  const request=event.request,url=new URL(request.url);
  if(request.method!=="GET"||url.origin!==self.location.origin)return;
  const guardPage=["/guard","/guard/","/guard/shifts","/guard/shifts/","/guard/instructions","/guard/instructions/","/guard/logbook","/guard/logbook/","/guard/visitors","/guard/visitors/","/guard/incidents","/guard/incidents/","/guard/handovers","/guard/handovers/","/guard/patrols","/guard/patrols/"].includes(url.pathname)||/^\/guard\/patrols\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/?$/i.test(url.pathname);
  if(request.mode==="navigate"&&guardPage){
    // HTTP errors and redirects are NOT offline: respect the server's authorization decision.
    event.respondWith(fetch(request,{cache:"no-store"}).catch(async()=>{
      const cached=await (await caches.open(CACHE)).match(OFFLINE);
      return cached??new Response("Sin conexión. Vuelve a conectar para entrar.",{status:503,headers:{"Content-Type":"text/plain; charset=utf-8","Cache-Control":"no-store"}});
    }));
    return;
  }
  if(!url.search&&ASSETS.has(url.pathname)){
    event.respondWith((async()=>await (await caches.open(CACHE)).match(url.pathname)??fetch(request))());
  }
});
