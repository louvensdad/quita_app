// Cliente mínimo do Chrome DevTools Protocol (Node 22+, WebSocket nativo). Sem dependências.
import { spawn } from 'node:child_process';
export async function openChrome(profile, { width = 1360, height = 1000, port = 9333, extra = [] } = {}) {
  const proc = spawn('google-chrome', ['--headless=new', '--disable-gpu', '--no-first-run', `--user-data-dir=${profile}`, `--remote-debugging-port=${port}`, `--window-size=${width},${height}`, ...extra, 'about:blank'], { stdio: 'ignore' });
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  let url;
  for (let i = 0; i < 60 && !url; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); url = t.find(x => x.type === 'page')?.webSocketDebuggerUrl; } catch { } if (!url) await sleep(250); }
  if (!url) throw new Error('Chrome não respondeu');
  const ws = new WebSocket(url); await new Promise(r => ws.addEventListener('open', r));
  let seq = 0; const pending = new Map(); const listeners = [];
  ws.addEventListener('message', m => { const d = JSON.parse(m.data); if (d.id && pending.has(d.id)) { const p = pending.get(d.id); pending.delete(d.id); d.error ? p.rej(new Error(d.error.message)) : p.res(d.result); } else if (d.method) listeners.forEach(l => l(d)); });
  const send = (method, params = {}) => new Promise((res, rej) => { const id = ++seq; pending.set(id, { res, rej }); ws.send(JSON.stringify({ id, method, params })); });
  const ev = async expr => { const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');
  const nav = async (u, wait = 1800) => { await send('Page.navigate', { url: u }); await sleep(wait); };
  const click = (sel, text = '') => ev(`(()=>{const el=[...document.querySelectorAll(${JSON.stringify(sel)})].find(e=>!${JSON.stringify(text)}||e.textContent.includes(${JSON.stringify(text)}));if(!el)throw new Error('não achei ${sel} ${text}');el.click();return true})()`);
  const fill = (sel, value) => ev(`(()=>{const el=document.querySelector(${JSON.stringify(sel)});if(!el)throw new Error('sem campo ${sel}');el.value=${JSON.stringify(String(value))};el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));return true})()`);
  const key = async (k, mods = 0) => { for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: k, code: k.length === 1 ? 'Key' + k.toUpperCase() : k, modifiers: mods, windowsVirtualKeyCode: k.length === 1 ? k.toUpperCase().charCodeAt(0) : k === 'Enter' ? 13 : k === 'ArrowDown' ? 40 : k === 'Escape' ? 27 : 0 }); };
  const text = sel => ev(`document.querySelector(${JSON.stringify(sel)})?.innerText ?? ''`);
  const close = () => { try { ws.close(); } catch { } proc.kill(); };
  return { send, ev, nav, click, fill, key, text, sleep, close, on: l => listeners.push(l) };
}
export function reporter() {
  const rows = []; return { check: (name, ok, extra = '') => rows.push([ok ? 'OK ' : 'FALHOU', name, extra]), error: e => rows.push(['ERRO', e.message, '']), print() { for (const r of rows) console.log(r.join(' | ')); const bad = rows.filter(r => r[0] !== 'OK ').length; console.log(bad ? `HÁ FALHAS (${bad})` : `TODOS OK (${rows.length})`); return bad; } };
}
