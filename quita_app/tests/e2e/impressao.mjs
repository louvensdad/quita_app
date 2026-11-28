// Plano para levar: PDF em A4 sem cartões estourando a página, data pt-BR e blocos recolhíveis abertos só durante a impressão.
import { openChrome, reporter } from './cdp.mjs';
const profile = process.argv[2], base = 'http://127.0.0.1:8123/';
const c = await openChrome(profile, { port: 9339 }), r = reporter();
try {
  await c.nav(base + 'manifest.webmanifest'); await c.ev('localStorage.clear(); true');
  await c.nav(base + '#plan', 2500); await c.ev(`document.querySelector('.entry-top .btn-ghost')?.click(); true`); await c.sleep(400); // pula a apresentação do primeiro acesso
  await c.ev(`document.querySelectorAll('dialog[open]').forEach(d=>d.close()); true`);
  const fechados = await c.ev(`document.querySelectorAll('#view details:not([open])').length`);
  // O navegador dispara beforeprint/afterprint; printToPDF também, e o código não pode perder o que abriu.
  await c.ev(`window.dispatchEvent(new Event('beforeprint')); true`); await c.sleep(200);
  r.check('blocos recolhíveis abrem para imprimir', fechados > 0 && (await c.ev(`document.querySelectorAll('#view details:not([open])').length`)) === 0, `${fechados} fechados antes`);
  await c.send('Emulation.setEmulatedMedia', { media: 'print' }); await c.sleep(200);
  r.check('data do cabeçalho em dd/mm/aaaa', /Gerado em \d{2}\/\d{2}\/\d{4}\./.test(await c.ev(`document.querySelector('.print-only')?.textContent ?? ''`)));
  const estouro = await c.ev(`[...document.querySelectorAll('#view .card')].filter(el=>{const p=el.parentElement.getBoundingClientRect(), b=el.getBoundingClientRect(); return b.right > p.right + 1 || el.scrollWidth > el.clientWidth + 1;}).map(el=>el.querySelector('h2')?.textContent).join(', ')`);
  r.check('nenhum cartão estoura a largura no papel', !estouro, estouro);
  r.check('botões somem no papel', await c.ev(`[...document.querySelectorAll('#view .btn')].every(b=>getComputedStyle(b).display==='none')`));
  const pdf = await c.send('Page.printToPDF', { paperWidth: 8.27, paperHeight: 11.69, printBackground: true });
  r.check('PDF gerado', pdf.data.length > 10000);
  await c.send('Emulation.setEmulatedMedia', { media: '' });
  await c.ev(`window.dispatchEvent(new Event('afterprint')); true`); await c.sleep(200);
  r.check('blocos voltam a fechar depois', (await c.ev(`document.querySelectorAll('#view details:not([open])').length`)) === fechados);
} catch (e) { r.error(e); }
c.close(); process.exit(r.print() ? 1 : 0);
