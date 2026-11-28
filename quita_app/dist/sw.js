/* Quita · uso offline: guarda os arquivos do app. Nunca guarda nem envia dados financeiros. */
const CACHE = 'quita-v3-1';
const FILES = ['./', 'index.html', 'style.css', 'print.css', 'manifest.webmanifest', 'js/engine.js', 'js/model.js', 'js/store.js', 'js/ui.js', 'js/views.js', 'js/views2.js', 'js/modals.js', 'js/app.js', 'icons/icon-192.png', 'icons/icon-512.png', 'icons/icon-180.png', 'icons/favicon-64.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith(fetch(e.request).then(r => { const copy = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copy)); return r; }).catch(() => caches.match(e.request).then(m => m || caches.match('index.html'))));
});
