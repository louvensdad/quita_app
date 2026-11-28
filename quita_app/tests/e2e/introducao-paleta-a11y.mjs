// Introdução no primeiro acesso, paleta Ctrl K, auditoria axe-core (claro e escuro) e instalabilidade do PWA.
// Uso: node tests/e2e/introducao-paleta-a11y.mjs <pasta-de-perfil> <caminho/axe.min.js>
import { readFileSync } from 'node:fs';
import { openChrome, reporter } from './cdp.mjs';
const [profile, axePath] = process.argv.slice(2); const base = 'http://127.0.0.1:8123/';
const R = reporter(); const c = await openChrome(profile);
try {
  // Introdução
  await c.nav(base + 'manifest.webmanifest'); await c.ev('localStorage.clear(); true');
  await c.nav(base + '#home', 2200);
  R.check('apresentação abre no primeiro acesso, fora da navegação', (await c.text('#intro-h')) === 'Organize' && await c.ev(`document.querySelector('.app').hidden && document.querySelector('.tabbar').hidden`));
  await c.click('.entry-actions .btn-primary', 'Continuar'); await c.sleep(150);
  R.check('apresentação avança para o passo 2', (await c.text('#intro-h')) === 'Planeje');
  await c.click('.entry-actions .btn-secondary', 'Já tenho uma conta'); await c.sleep(300);
  R.check('login sem provedor fica indisponível e explica', (await c.text('.entry-auth')).includes('Login não configurado') && await c.ev(`document.querySelector('.auth-form button[type=submit]').disabled`));
  await c.click('.entry-auth .btn-secondary', 'Continuar sem conta'); await c.sleep(300);
  R.check('sem conta volta para a apresentação', (await c.text('#intro-h')).length > 0);
  await c.click('.entry-dots button:last-child'); await c.sleep(150);
  await c.click('.entry-actions .btn-primary', 'Começar agora'); await c.sleep(400);
  R.check('introdução abre depois da apresentação', (await c.text('dialog')).includes('Seu espaço para recomeçar') && !(await c.ev(`!!document.querySelector('.entry')`)));
  await c.click('dialog .choice', 'Usar meus números'); await c.sleep(200);
  await c.fill('dialog input[name=wname]', 'Ana Souza'); await c.fill('dialog input[name=wincome]', '3000'); await c.fill('dialog input[name=wexp]', '1800'); await c.fill('dialog input[name=wres]', '200');
  R.check('introdução calcula o disponível', (await c.text('dialog')).replace(/\u00a0/g, ' ').includes('R$ 1.000,00'));
  await c.click('dialog button[type=submit]', 'Continuar'); await c.sleep(200);
  await c.fill('dialog input[name=wdname]', 'Cartão A'); await c.fill('dialog input[name=wdbal]', '2000'); await c.fill('dialog input[name=wdmin]', '200'); await c.fill('dialog input[name=wdrate]', '9'); await c.fill('dialog input[name=wdday]', '31');
  await c.click('dialog button[type=submit]', 'Adicionar'); await c.sleep(200);
  await c.fill('dialog input[name=wdname]', 'Luz'); await c.fill('dialog input[name=wdbal]', '300'); await c.fill('dialog input[name=wdmin]', '100'); await c.fill('dialog input[name=wdday]', '10');
  await c.click('dialog button[type=submit]', 'Adicionar'); await c.sleep(200);
  R.check('introdução lista as dívidas', (await c.text('dialog')).includes('Luz') && (await c.text('dialog')).includes('taxa não informada'));
  await c.click('dialog .btn-primary', 'Continuar'); await c.sleep(200);
  R.check('último passo sugere o disponível', await c.ev(`document.querySelector('dialog input[name=wbudget]').value`) === '1000');
  await c.click('dialog button[type=submit]', 'Ver meu plano'); await c.sleep(500);
  const st = await c.ev(`JSON.parse(localStorage.getItem('quita-v3'))`);
  R.check('introdução salva estado real (sem exemplos)', st && st.demo === false && st.onboarded === true && st.debts.length === 2 && st.budget === 1000, JSON.stringify({ demo: st?.demo, n: st?.debts?.length, b: st?.budget }));
  R.check('saudação usa o nome', (await c.text('#view h1')).includes('Ana'));
  await c.nav(base + '#home'); R.check('introdução não reabre depois', !(await c.ev(`document.querySelector('dialog').open`)));

  // Paleta
  await c.key('k', 2); await c.sleep(300);
  R.check('Ctrl K abre a paleta', (await c.text('dialog')).includes('Ir para'));
  await c.fill('#pal-q', 'calend'); await c.sleep(100);
  R.check('paleta filtra', await c.ev(`document.querySelectorAll('#pal [role=option]').length`) === 1);
  await c.ev(`document.querySelector('#pal-q').dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true})); true`); await c.sleep(400);
  R.check('Enter executa o comando e vai para o Calendário', (await c.text('#view h1')).includes('Calendário'));

  // Acessibilidade (axe-core, WCAG 2.1 A/AA) em todas as telas e nos dois temas
  const axe = readFileSync(axePath, 'utf8');
  const screens = ['home', 'debts', 'plan', 'lab', 'negotiate', 'calendar', 'budget', 'save', 'accounts', 'settings'];
  for (const theme of ['light', 'dark']) {
    await c.ev(`(()=>{const s=JSON.parse(localStorage.getItem('quita-v3'));s.theme='${theme}';localStorage.setItem('quita-v3',JSON.stringify(s));return true})()`);
    for (const sc of screens) {
      await c.nav(base + '#' + sc, 1500);
      if (!(await c.ev('!!window.axe'))) await c.ev(axe + '; true');
      const v = await c.ev(`axe.run(document,{runOnly:{type:'tag',values:['wcag2a','wcag2aa','wcag21a','wcag21aa']},resultTypes:['violations']}).then(r=>r.violations.map(x=>x.id+'('+x.nodes.length+'): '+x.nodes.slice(0,2).map(n=>n.target.join(' ')).join(' ; ')))`);
      R.check(`axe ${theme} #${sc}`, v.length === 0, v.join(' || '));
    }
  }
  // Alvos de toque e texto mínimo (regras do pacote: 44 px e 12 px)
  await c.nav(base + '#home');
  const small = await c.ev(`[...document.querySelectorAll('#view *')].filter(e=>e.childNodes.length&&[...e.childNodes].some(n=>n.nodeType===3&&n.textContent.trim())&&e.getBoundingClientRect().width>0&&parseFloat(getComputedStyle(e).fontSize)<12).map(e=>e.tagName+'.'+e.className+':'+getComputedStyle(e).fontSize).slice(0,5)`);
  R.check('nenhum texto abaixo de 12 px na tela Hoje', small.length === 0, small.join(', '));
  const tiny = await c.ev(`[...document.querySelectorAll('#view button, #view a, .topbar button')].filter(e=>{const r=e.getBoundingClientRect();return r.width>0&&(r.height<36)}).map(e=>e.textContent.trim().slice(0,20)+':'+Math.round(e.getBoundingClientRect().height)).slice(0,8)`);
  R.check('botões com altura mínima (36 px pequenos, 44 px padrão)', tiny.length === 0, tiny.join(', '));

  // PWA instalável segundo o próprio Chrome
  await c.nav(base + '#home', 2500);
  const inst = await c.send('Page.getInstallabilityErrors');
  R.check('PWA instalável (sem erros de instalabilidade)', inst.installabilityErrors.length === 0, JSON.stringify(inst.installabilityErrors));
  const manifest = await c.send('Page.getAppManifest');
  R.check('manifest lido pelo Chrome sem erros', manifest.errors.length === 0, JSON.stringify(manifest.errors));
} catch (e) { R.error(e); }
c.close(); process.exit(R.print() ? 1 : 0);
