// Folha de confirmação do app (no lugar de window.confirm): cancelar não altera nada, confirmar executa.
import { openChrome, reporter } from './cdp.mjs';
const profile = process.argv[2], base = 'http://127.0.0.1:8123/';
const c = await openChrome(profile, { port: 9334 }), r = reporter();
try {
  let nativo = false;
  c.on(m => { if (m.method === 'Page.javascriptDialogOpening') { nativo = true; c.send('Page.handleJavaScriptDialog', { accept: false }); } });
  await c.nav(base + 'manifest.webmanifest'); await c.ev('localStorage.clear(); true');
  await c.nav(base + '#debts', 2500);
  await c.ev(`document.querySelectorAll('dialog[open]').forEach(d=>d.close()); true`);
  const antes = await c.ev(`document.querySelectorAll('.debt-card').length`);
  await c.click('.debt-card button', 'Detalhes'); await c.sleep(300);
  await c.click('dialog .btn-danger'); await c.sleep(300);
  r.check('folha de confirmação abre no diálogo do app', (await c.text('#dlg-title')).includes('Excluir esta dívida?'), await c.text('#dlg-title'));
  r.check('foco vai para Cancelar em ação de perigo', await c.ev(`document.activeElement?.id === 'confirm-no'`));
  await c.click('#confirm-no'); await c.sleep(300);
  r.check('cancelar fecha e mantém a dívida', !(await c.ev(`document.querySelector('dialog.dlg').open`)) && (await c.ev(`document.querySelectorAll('.debt-card').length`)) === antes);
  await c.click('.debt-card button', 'Detalhes'); await c.sleep(300);
  await c.click('dialog .btn-danger'); await c.sleep(300);
  await c.click('#confirm-yes'); await c.sleep(400);
  r.check('confirmar exclui a dívida', (await c.ev(`document.querySelectorAll('.debt-card').length`)) === antes - 1);
  await c.nav(base + '#settings', 1500);
  await c.click('button', 'Apagar meus dados deste navegador'); await c.sleep(300);
  r.check('apagar dados oferece cópia antes', (await c.text('dialog.dlg')).includes('Guarde uma cópia antes'));
  r.check('botão de apagar usa estilo de perigo', await c.ev(`document.querySelector('#confirm-yes').classList.contains('btn-danger')`));
  await c.key('Escape'); await c.sleep(300);
  r.check('dados continuam após cancelar', await c.ev(`!!localStorage.getItem('quita-v3')`));
  r.check('Esc fecha a folha sem apagar', !(await c.ev(`document.querySelector('dialog.dlg').open`)));
  r.check('nenhuma caixa nativa do navegador', !nativo);
} catch (e) { r.error(e); }
c.close(); process.exit(r.print() ? 1 : 0);
