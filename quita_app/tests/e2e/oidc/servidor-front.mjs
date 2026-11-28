// Servidor estático do build Angular com proxy de /api para o backend e oidc-config.json de teste.
// Uso: node servidor-front.mjs <pasta-browser> <porta> <url-backend> <issuer> <client-id>
import http from 'node:http'; import { readFile } from 'node:fs/promises'; import { extname, join, normalize } from 'node:path';
const [root, port, backend, issuer, clientId] = process.argv.slice(2);
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.png': 'image/png', '.ico': 'image/x-icon', '.svg': 'image/svg+xml' };
http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  if (url.pathname.startsWith('/api/')) {
    const body = []; for await (const c of req) body.push(c);
    const r = await fetch(backend + url.pathname + url.search, { method: req.method, headers: Object.fromEntries(Object.entries(req.headers).filter(([k]) => !['host', 'connection', 'content-length'].includes(k))), body: body.length ? Buffer.concat(body) : undefined }).catch(() => null);
    if (!r) { res.writeHead(502); return res.end(); }
    res.writeHead(r.status, Object.fromEntries([...r.headers].filter(([k]) => !['content-encoding', 'transfer-encoding', 'content-length'].includes(k)))); return res.end(Buffer.from(await r.arrayBuffer()));
  }
  if (url.pathname === '/oidc-config.json') { res.writeHead(200, { 'content-type': 'application/json' }); return res.end(JSON.stringify({ issuer, clientId, redirectUri: '', postLogoutRedirectUri: '' })); }
  const path = normalize(join(root, url.pathname === '/' ? 'index.html' : url.pathname));
  if (!path.startsWith(normalize(root))) { res.writeHead(403); return res.end(); }
  try { const data = await readFile(path); res.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream' }); res.end(data); }
  catch { const data = await readFile(join(root, 'index.html')); res.writeHead(200, { 'content-type': types['.html'] }); res.end(data); }
}).listen(Number(port), '127.0.0.1');
