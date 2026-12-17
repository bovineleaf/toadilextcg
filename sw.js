/* ToadilTCG: caché para que la web y las imágenes de cartas carguen más rápido */
const V='tt-v3',IMG='tt-img-v1',LIB='tt-lib-v1',MAX=900;
self.addEventListener('install',e=>{self.skipWaiting()});
self.addEventListener('activate',e=>{e.waitUntil((async()=>{for(const k of await caches.keys())if(k!==V&&k!==IMG&&k!==LIB)await caches.delete(k);await self.clients.claim()})())});
const isImg=r=>r.destination==='image'||/\.(png|jpe?g|webp|gif|avif)(\?|$)/i.test(r.url);
async function trim(c){const k=await c.keys();if(k.length>MAX)for(const x of k.slice(0,k.length-MAX))await c.delete(x)}
self.addEventListener('fetch',e=>{const r=e.request;if(r.method!=='GET')return;const u=new URL(r.url);
 if(u.hostname.endsWith('supabase.co')||u.pathname.includes('/auth/'))return;
 if(u.hostname==='cdn.jsdelivr.net'||u.hostname==='tessdata.projectnaptha.com'){e.respondWith((async()=>{const c=await caches.open(LIB),m=await c.match(r);if(m)return m;const n=await fetch(r);if(n&&(n.ok||n.type==='opaque'))c.put(r,n.clone());return n})());return}
 if(/\/cat-(es|ja)\.json$/.test(u.pathname)){e.respondWith((async()=>{const c=await caches.open(V);try{const n=await fetch(r);if(n&&n.ok){c.put(r,n.clone());return n}throw 0}catch(x){return(await c.match(r))||Response.error()}})());return}
 if(isImg(r)){e.respondWith((async()=>{const c=await caches.open(IMG),m=await c.match(r);if(m)return m;try{const n=await fetch(r);if(n&&(n.ok||n.type==='opaque')){c.put(r,n.clone()).then(()=>trim(c));}return n}catch(x){return m||Response.error()}})());return}
 if(r.mode==='navigate'&&u.origin===location.origin){e.respondWith((async()=>{const c=await caches.open(V);try{const n=await Promise.race([fetch(r),new Promise((_,j)=>setTimeout(j,4000))]);if(n&&n.ok)c.put(u.pathname,n.clone());return n}catch(x){return(await c.match(u.pathname))||(await c.match(r,{ignoreSearch:true}))||Response.error()}})())}});
