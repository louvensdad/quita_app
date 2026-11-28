// Fases (aperto, saindo, venceu) com a paleta fixa do design kit no claro e no escuro, e o fluxo de Guardar e investir (caixinha, guardar, retirar, persistência).
// Uso: servir dist/quita-web/browser em 127.0.0.1:8123 e rodar `node tests/e2e/fases-guardar.mjs <perfil>`.
import { openChrome, reporter } from './cdp.mjs';
const profile = process.argv[2], base = 'http://127.0.0.1:8123/';
const c = await openChrome(profile, { port: 9445 }), r = reporter();
const reload = async (hash) => { await c.nav('about:blank', 300); await c.nav(base + hash, 2200); };
try {
  await c.nav(base, 2000);
  const setState = async (mut, theme) => {
    await c.ev(`(()=>{const s=QuitaStore.defaults();s.onboarded=true;s.theme='${theme}';${mut};localStorage.setItem('quita-v3',JSON.stringify(s));localStorage.removeItem('quita-guardar-v1');localStorage.removeItem('quita-cores-fase');return 1})()`);
    await reload('#home');
  };
  // Design kit: verde é identidade permanente. A fase continua marcada na faixa da jornada, mas as cores não mudam.
  for (const [ph, mut] of [['aperto', ''], ['saindo', 's.paid=5000'], ['venceu', 's.debts.forEach(d=>d.balance=0);s.paid=12180']]) {
    for (const theme of ['light', 'dark']) {
      await setState(mut, theme);
      const got = await c.ev(`[document.documentElement.dataset.phase, getComputedStyle(document.documentElement).getPropertyValue('--hero-a').trim(), document.querySelector('.phase-steps [aria-current=step]')?.dataset.step, getComputedStyle(document.body).backgroundColor]`);
      const bg = theme === 'dark' ? 'rgb(3, 17, 13)' : 'rgb(243, 248, 244)';
      r.check(`fase ${ph} (${theme}) mantém o verde do kit`, got[0] === ph && got[1] === '#0F4A33' && got[2] === ph && got[3] === bg, got.join(' '));
    }
  }
  // Guardar e investir
  await reload('#save');
  await c.click('button', 'Criar reserva de emergência'); await c.sleep(200);
  r.check('reserva criada com 3 meses do essencial', (await c.text('.goal-row')).includes('6.900,00'));
  await c.fill('input[name=moveAmount]', 500); await c.click('button[type=submit]', 'Registrar guardado'); await c.sleep(200);
  r.check('guardar soma no total', (await c.text('.grid-4 .stat .value')).includes('500,00'));
  await c.click('.seg button', 'Retirar'); await c.fill('input[name=moveAmount]', 900); await c.click('button[type=submit]', 'Registrar retirada'); await c.sleep(200);
  r.check('retirada maior que o guardado é recusada', (await c.text('.grid-4 .stat .value')).includes('500,00') && (await c.ev(`document.body.innerText.includes('Não dá para retirar mais')`)));
  await c.fill('input[name=moveAmount]', 200); await c.click('button[type=submit]', 'Registrar retirada'); await c.sleep(200);
  r.check('retirada desconta do total', (await c.text('.grid-4 .stat .value')).includes('300,00'));
  r.check('simulação parte do total guardado', await c.ev(`document.querySelector('input[name=simStart]').value`) === '300');
  await reload('#save');
  r.check('caixinha e movimentos persistem', (await c.text('.grid-4 .stat .value')).includes('300,00') && (await c.ev(`document.querySelectorAll('.list-row').length`)) === 2);
  await c.click('button', 'Desfazer'); await c.sleep(200);
  r.check('desfazer movimento', (await c.text('.grid-4 .stat .value')).includes('500,00'));
} catch (e) { r.error(e); }
const bad = r.print(); c.close(); process.exit(bad ? 1 : 0);
