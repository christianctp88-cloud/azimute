/* Azimute: guarda o site e os dados no aparelho para abrir rápido e sem internet. */
const C="azimute-v1",BIG=/\/(data|leistxt)\.json$|\.enc$/;
self.addEventListener("install",()=>self.skipWaiting());
self.addEventListener("activate",e=>e.waitUntil(self.clients.claim()));
async function tell(msg){(await self.clients.matchAll()).forEach(c=>c.postMessage(msg))}
self.addEventListener("fetch",e=>{const r=e.request,u=new URL(r.url);if(r.method!=="GET"||u.origin!==location.origin)return;
  if(BIG.test(u.pathname)){e.respondWith((async()=>{const c=await caches.open(C),hit=await c.match(u.pathname);
    const net=fetch(r,{cache:"no-cache"}).then(async res=>{if(res.ok){const old=hit&&(hit.headers.get("etag")||hit.headers.get("last-modified")),nw=res.headers.get("etag")||res.headers.get("last-modified");await c.put(u.pathname,res.clone());if(hit&&old!==nw)tell({t:"data-new"})}return res});
    if(hit){e.waitUntil(net.catch(()=>{}));return hit}return net})());return}
  // páginas, ícones e o resto: rede primeiro (para pegar a versão nova); sem internet, a cópia guardada
  e.respondWith(fetch(r).then(res=>{if(res.ok){const cp=res.clone();caches.open(C).then(c=>c.put(r,cp))}return res}).catch(async()=>(await caches.match(r))||(r.mode==="navigate"?(await caches.match("./index.html"))||(await caches.match("./")):Response.error())));
});
