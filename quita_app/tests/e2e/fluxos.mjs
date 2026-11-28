// Teste de ponta a ponta no Chrome real via CDP: diálogos, persistência quita-v3, migração v2, PWA offline.
import { spawn } from 'node:child_process';
const profile = process.argv[2], base = 'http://127.0.0.1:8123/';
const chrome = spawn('google-chrome', ['--headless=new', '--disable-gpu', '--no-first-run', `--user-data-dir=${profile}`, '--remote-debugging-port=9333', '--window-size=1360,1000', 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ws, seq = 0; const pending = new Map();
async function connect() {
  for (let i = 0; i < 40; i++) { try { const t = await (await fetch('http://127.0.0.1:9333/json')).json(); const page = t.find(x => x.type === 'page'); if (page) return page.webSocketDebuggerUrl; } catch {} await sleep(250); }
  throw new Error('Chrome não respondeu');
}
const send = (method, params = {}) => new Promise((res, rej) => { const id = ++seq; pending.set(id, { res, rej }); ws.send(JSON.stringify({ id, method, params })); });
const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
const nav = async (url) => { await send('Page.navigate', { url }); await sleep(1800); };
const click = (sel, text) => ev(`(()=>{const el=[...document.querySelectorAll(${JSON.stringify(sel)})].find(e=>!${JSON.stringify(text||'')}||e.textContent.includes(${JSON.stringify(text||'')}));if(!el)throw new Error('não achei ${sel} ${text||''}');el.click();return true})()`);
const fill = (sel, value) => ev(`(()=>{const el=document.querySelector(${JSON.stringify(sel)});if(!el)throw new Error('sem campo ${sel}');el.value=${JSON.stringify(String(value))};el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));return true})()`);
const text = sel => ev(`document.querySelector(${JSON.stringify(sel)})?.innerText ?? ''`);
const results = []; const check = (name, ok, extra = '') => { results.push([ok ? 'OK ' : 'FALHOU', name, extra]); };
try {
  ws = new WebSocket(await connect());
  await new Promise(r => ws.addEventListener('open', r));
  ws.addEventListener('message', m => { const d = JSON.parse(m.data); if (d.id && pending.has(d.id)) { const p = pending.get(d.id); pending.delete(d.id); d.error ? p.rej(new Error(d.error.message)) : p.res(d.result); } });
  await send('Page.enable'); await send('Runtime.enable'); await send('Network.enable');

  // 1. Migração: grava quita-v2 antes de abrir o app.
  await nav(base + 'manifest.webmanifest');
  await ev(`localStorage.clear(); localStorage.setItem('quita-v2', JSON.stringify({version:2,name:'Teste V2',demo:false,income:3000,expenses:1500,reserve:100,budget:600,method:'avalanche',paid:0,debts:[{id:7,name:'Conta antiga',balance:900,rate:null,minimum:150,day:31,essential:true}],history:[]})); true`);
  await nav(base + '#home');
  const h1 = await text('#view h1');
  check('migração v2 → v3 carrega dados', h1.includes('Teste'), h1);
  check('aviso de migração aparece', (await text('#view')).includes('quita-v2'));
  check('taxa desconhecida sinalizada', (await text('#view')).includes('sem taxa'));
  check('essencial vem primeiro no foco', (await text('.hero')).includes('Conta antiga'));
  check('moeda pt-BR', /R\$\s?\d{1,3}(\.\d{3})*,\d{2}/.test(await text('.hero .amount')), await text('.hero .amount'));

  // 2. Nova dívida pelo diálogo.
  await click('.topbar .btn-primary', 'Nova dívida'); await sleep(300);
  check('diálogo abre como modal', await ev(`document.querySelector('dialog.dlg').open`));
  await fill('dialog input[name=name]', 'Cartão Teste'); await fill('dialog input[name=balance]', '1000'); await fill('dialog input[name=minimum]', '100'); await fill('dialog input[name=rate]', '5'); await fill('dialog input[name=day]', '15');
  await click('dialog button[type=submit]'); await sleep(400);
  check('dívida cadastrada fecha o diálogo', !(await ev(`document.querySelector('dialog.dlg').open`)));
  await nav(base + '#debts');
  check('dívida aparece na lista', (await text('#view')).includes('Cartão Teste'));
  check('quita-v3 gravado após alteração', await ev(`JSON.parse(localStorage.getItem('quita-v3')).debts.length`) === 2);
  check('quita-v2 continua guardado', await ev(`!!localStorage.getItem('quita-v2')`));

  // 3. Pagamento e desfazer.
  await ev(`[...document.querySelectorAll('.debt-card')].find(c=>c.innerText.includes('Cartão Teste')).querySelector('.btn-primary').click(); true`); await sleep(300);
  await fill('dialog input[name=amount]', '250'); await click('dialog button[type=submit]'); await sleep(400);
  const bal = await ev(`JSON.parse(localStorage.getItem('quita-v3')).debts.find(d=>d.name==='Cartão Teste').balance`);
  check('pagamento local reduz saldo', bal === 750, String(bal));
  check('histórico mostra pagamento', (await text('#view')).includes('pagamento registrado'));
  await click('#view .list-row .btn-ghost', 'Desfazer'); await sleep(400);
  check('desfazer devolve o saldo', await ev(`JSON.parse(localStorage.getItem('quita-v3')).debts.find(d=>d.name==='Cartão Teste').balance`) === 1000);

  // 4. Persistência após recarregar, modo discreto e tema.
  await nav(base + '#settings');
  await click('#view .seg button', 'Escuro'); await sleep(200);
  await ev(`document.querySelector('#view input[type=checkbox]').click(); true`); await sleep(200);
  await nav(base + '#debts');
  check('dados persistem após recarregar', (await text('#view')).includes('Cartão Teste'));
  check('tema escuro persiste', await ev(`document.documentElement.dataset.theme`) === 'dark');
  check('modo discreto borra valores', await ev(`getComputedStyle(document.querySelector('#view .money')).filter`).then(f => f.includes('blur')));

  // 5. Navegação móvel não testada aqui; mês apertado e simulação.
  await nav(base + '#home'); await click('#view .btn-secondary', 'apertado'); await sleep(300);
  check('mês apertado abre', (await text('dialog')).includes('Reorganizar'));
  await ev(`document.querySelector('dialog.dlg').close(); true`);
  await nav(base + '#lab'); await click('#view .chip', 'Bico'); await sleep(300);
  check('simulador recalcula com evento', (await text('#view')).includes('O que seu cenário muda'));
  await click('#view .btn-ghost', 'Guardar este cenário'); await sleep(300);
  check('cenário guardado localmente', await ev(`JSON.parse(localStorage.getItem('quita-v3')).scenarios.length`) === 1);

  // 6. Exportar ICS gera arquivo válido (intercepta o blob).
  await nav(base + '#calendar');
  const ics = await ev(`new Promise(r=>{const o=URL.createObjectURL;URL.createObjectURL=b=>{b.text().then(r);return o.call(URL,b)};[...document.querySelectorAll('#view button')].find(b=>b.textContent.includes('.ics')).click()})`);
  const lines = ics.split('\r\n');
  // Regra do model.js: 12 meses a partir do atual, sem evento já vencido no mês corrente (dia 15 < hoje 18 → 11; dia 31 → 12).
  const expected = [15, 31].reduce((a, day) => a + (Math.min(day, new Date(new Date().getFullYear(), new Date().getMonth() + 1, 0).getDate()) >= new Date().getDate() ? 12 : 11), 0);
  check('ICS: 12 meses por dívida, sem evento já vencido', (ics.match(/BEGIN:VEVENT/g) || []).length === expected, (ics.match(/BEGIN:VEVENT/g) || []).length + ' de ' + expected);
  check('ICS: alarme 1 dia antes em cada evento', (ics.match(/TRIGGER:-P1D/g) || []).length === expected);
  check('ICS: linhas até 75 bytes', Math.max(...lines.map(l => Buffer.byteLength(l))) <= 75);
  check('ICS: sem valores por padrão', !ics.includes('R$'));

  // 7. PWA: service worker ativo e app abre sem rede.
  const swReady = await ev(`navigator.serviceWorker.ready.then(r=>!!r.active).catch(()=>false)`);
  check('service worker ativo', swReady);
  await nav(base + '#home'); await sleep(800);
  await send('Network.emulateNetworkConditions', { offline: true, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
  await nav(base + '#plan'); await sleep(800);
  const off = await text('#view h1');
  check('abre offline (sem rede)', off.includes('Meu plano'), off);
  await send('Network.emulateNetworkConditions', { offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
  const manifest = await ev(`fetch('/manifest.webmanifest').then(r=>r.json()).then(m=>m.icons.map(i=>i.sizes+':'+(i.purpose||'')).join(','))`);
  check('manifest com 192, 512 e maskable', manifest.includes('192x192') && manifest.includes('512x512') && manifest.includes('maskable'), manifest);
} catch (e) { results.push(['ERRO', e.message, '']); }
for (const r of results) console.log(r.join(' | '));
console.log(results.filter(r => r[0] !== 'OK ').length ? 'HÁ FALHAS' : 'TODOS OS FLUXOS OK');
ws?.close(); chrome.kill();
process.exit(0);
