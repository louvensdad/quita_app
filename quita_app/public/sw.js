/* Quita · uso offline: guarda só os arquivos do app (rede primeiro, cache como reserva).
   Nunca guarda respostas da API, tokens ou dados financeiros. */
const CACHE = 'quita-web-v1';
const SHELL = ['/', '/index.html', '/manifest.webmanifest', '/js/engine.js', '/js/model.js', '/js/store.js',
  '/icons/icon-192.png', '/icons/icon-512.png', '/icons/icon-180.png', '/icons/favicon-64.png', '/favicon.ico'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return;
  if (url.pathname.startsWith('/api/') || url.pathname === '/oidc-config.json' || url.search.includes('code=')) return;
  e.respondWith(fetch(e.request).then(r => {
    if (r.ok && r.type === 'basic') { const copy = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copy)); }
    return r;
  }).catch(() => caches.match(e.request).then(m => m || (e.request.mode === 'navigate' ? caches.match('/index.html') : undefined))));
});
