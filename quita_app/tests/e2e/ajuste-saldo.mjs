// Ajustar saldo: corrige o saldo informado pelo credor, confirma a data e não conta como pagamento.
import { openChrome, reporter } from './cdp.mjs';
const profile = process.argv[2], base = 'http://127.0.0.1:8123/';
const c = await openChrome(profile, { port: 9337 }), r = reporter();
try {
  await c.nav(base + 'manifest.webmanifest'); await c.ev('localStorage.clear(); true');
  await c.nav(base + '#debts', 2500); await c.ev(`document.querySelectorAll('dialog[open]').forEach(d=>d.close()); true`);
  const nome = await c.text('.debt-card .title-sm, .debt-card h3');
  await c.click('.debt-card button', 'Detalhes'); await c.sleep(300);
  await c.click('dialog button', 'Ajustar saldo'); await c.sleep(300);
  r.check('diálogo de ajuste abre', (await c.text('#dlg-title')) === 'Ajustar saldo');
  r.check('avisa que não é pagamento', (await c.text('dialog.dlg')).includes('Isto não é um pagamento'));
  await c.fill('dialog input[name=adjust]', '-5'); await c.click('dialog button[type=submit]'); await c.sleep(300);
  r.check('recusa saldo negativo', (await c.text('dialog.dlg')).includes('Informe um saldo válido') && await c.ev(`document.querySelector('dialog.dlg').open`));
  await c.fill('dialog input[name=adjust]', '1300'); await c.click('dialog button[type=submit]'); await c.sleep(500);
  r.check('fecha após registrar', !(await c.ev(`document.querySelector('dialog.dlg').open`)));
  const st = JSON.parse(await c.ev(`localStorage.getItem('quita-v3')`));
  const d = st.debts.find(x => Math.abs(x.balance - 1300) < 0.01);
  r.check('saldo gravado', !!d, nome);
  const hoje = await c.ev(`(()=>{const n=new Date();return n.getFullYear()+'-'+String(n.getMonth()+1).padStart(2,'0')+'-'+String(n.getDate()).padStart(2,'0')})()`);
  r.check('saldo marcado como confirmado hoje', d?.confirmedAt === hoje, d?.confirmedAt);
  const adj = st.history.filter(h => h.kind === 'adjustment');
  r.check('histórico tem um ajuste de +60', adj.length === 1 && Math.abs(adj[0].amount - 60) < 0.01, JSON.stringify(adj));
  r.check('ajuste não entra no total pago', !st.history.some(h => h.kind !== 'adjustment'));
  r.check('histórico mostra "ajuste de saldo"', (await c.text('#view')).includes('ajuste de saldo'));
} catch (e) { r.error(e); }
c.close(); process.exit(r.print() ? 1 : 0);
