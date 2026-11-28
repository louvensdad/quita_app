// Login OIDC real (Keycloak, Authorization Code + PKCE) no Chrome, contra o backend com PostgreSQL.
// Uso: node tests/e2e/oidc/login-real.mjs <pasta-de-perfil>
import { openChrome, reporter } from '../cdp.mjs';
const base = 'http://127.0.0.1:4200/'; const R = reporter(); const c = await openChrome(process.argv[2], { port: 9334 });
const authRequests = [];
c.on(m => { if (m.method === 'Network.requestWillBeSent' && m.params.request.url.includes('/protocol/openid-connect/auth')) authRequests.push(m.params.request.url); });
const users = { ana: 'senha-de-teste-ana', bruno: 'senha-de-teste-bruno' };
const login = async user => {
  await c.click('.topbar button', 'Entrar'); await c.sleep(300); await c.click('.auth-form button[type=submit]', 'Continuar para entrar'); await c.sleep(2500);
  R.check(`${user}: redirecionado ao provedor`, (await c.ev('location.host')) === '127.0.0.1:' + (process.env.KC_PORT || '8180'));
  const req = new URL(authRequests.at(-1) ?? 'http://x/');
  R.check(`${user}: Authorization Code com PKCE S256`, req.searchParams.get('response_type') === 'code' && req.searchParams.get('code_challenge_method') === 'S256' && (req.searchParams.get('code_challenge') ?? '').length >= 43, req.search.slice(0, 120));
  await c.fill('#username', user); await c.fill('#password', users[user]); await c.click('#kc-login'); await c.sleep(3500);
};
const token = () => c.ev(`(()=>{const k=Object.keys(sessionStorage).find(k=>k.startsWith('oidc.user:'));return k?JSON.parse(sessionStorage.getItem(k)).access_token:null})()`);
const api = (path, opts = {}) => c.ev(`(async()=>{const k=Object.keys(sessionStorage).find(k=>k.startsWith('oidc.user:'));const t=k?JSON.parse(sessionStorage.getItem(k)).access_token:'';const o=${JSON.stringify(opts)};const r=await fetch('/api/v1${path}',{...o,headers:{'Authorization':'Bearer '+t,'Content-Type':'application/json',...(o.headers||{})}});return {status:r.status,body:await r.text()}})()`);
try {
  // 1. Dados locais antes do login (pela introdução) e um pagamento local.
  await c.nav(base + 'manifest.webmanifest'); await c.ev('localStorage.clear(); sessionStorage.clear(); true');
  await c.nav(base + '#home', 2200);
  await c.click('.entry-top .btn-ghost', 'Pular'); await c.sleep(400);
  await c.click('dialog .choice', 'Usar meus números'); await c.sleep(200);
  await c.fill('dialog input[name=wincome]', '3000'); await c.fill('dialog input[name=wexp]', '1500');
  await c.click('dialog button[type=submit]', 'Continuar'); await c.sleep(200);
  await c.fill('dialog input[name=wdname]', 'Cartão do aparelho'); await c.fill('dialog input[name=wdbal]', '1200'); await c.fill('dialog input[name=wdmin]', '150'); await c.fill('dialog input[name=wdrate]', '8'); await c.fill('dialog input[name=wdday]', '20');
  await c.click('dialog button[type=submit]', 'Adicionar'); await c.sleep(150); await c.click('dialog .btn-primary', 'Continuar'); await c.sleep(150);
  await c.click('dialog button[type=submit]', 'Ver meu plano'); await c.sleep(400);
  await c.nav(base + '#debts'); await c.click('.debt-card .btn-primary', 'Pagar'); await c.sleep(300); await c.fill('dialog input[name=amount]', '150'); await c.click('dialog button[type=submit]'); await c.sleep(400);
  R.check('sem login: dados só no aparelho', (await c.text('.privacy-note')).includes('só neste aparelho'));
  // Uma caixinha no aparelho, com R$ 200 guardados.
  await c.nav(base + '#save', 1500);
  await c.click('#view button', 'Criar reserva de emergência'); await c.sleep(200);
  await c.fill('input[name=moveAmount]', '200'); await c.click('#view button[type=submit]', 'Registrar guardado'); await c.sleep(300);
  R.check('sem login: caixinha guardada só no aparelho', (await c.ev(`JSON.parse(localStorage.getItem('quita-guardar-v1')).moves.length`)) === 1 && (await c.text('#view .badge')).includes('Só neste aparelho'));

  // 2. Login real como Ana.
  await login('ana');
  R.check('ana: voltou autenticada ao app', (await c.ev('location.host')) === '127.0.0.1:4200' && !!(await token()));
  R.check('ana: tokens só em sessionStorage', await c.ev(`!Object.keys(localStorage).some(k=>k.startsWith('oidc'))`));
  R.check('ana: URL sem code/state após callback', !(await c.ev('location.search')).includes('code='));
  // Começa de uma conta limpa (também testa a exclusão LGPD no fluxo real).
  R.check('ana: exclusão sem confirmação recusada', (await api('/data', { method: 'DELETE', body: JSON.stringify({ confirmation: 'sim' }) })).status === 400);
  R.check('ana: exclusão LGPD da conta', (await api('/data', { method: 'DELETE', body: JSON.stringify({ confirmation: 'APAGAR MEUS DADOS' }) })).status === 204);
  await c.send('Page.reload'); await c.sleep(2500);
  await c.nav(base + '#accounts', 2500);
  R.check('ana: conta conectada e servidor respondeu', (await c.text('#view')).includes('Conta Quita conectada'), (await c.text('.account-card')).slice(0, 80));
  R.check('ana: nome do login no app', (await c.text('.crumb')).includes('Ana'));
  R.check('ana: conta começa vazia (nada enviado sem autorização)', JSON.parse((await api('/debts')).body).length === 0);

  // 3. Enviar dados do aparelho com consentimento.
  await c.nav(base + '#settings', 2500);
  await c.click('#view button', 'Enviar dados deste aparelho'); await c.sleep(300);
  R.check('ana: pede autorização antes de enviar', (await c.text('#view')).includes('Autorizo o envio'));
  await c.ev(`[...document.querySelectorAll('#view label.check input')].find(i=>i.closest('label').innerText.includes('Autorizo')).click(); true`);
  await c.click('#view button', 'Continuar'); await c.sleep(1200);
  R.check('ana: resumo antes de enviar', (await c.text('#view')).includes('1 dívida(s) nova(s)') && (await c.text('#view')).includes('1 pagamento(s) novo(s)') && (await c.text('#view')).includes('1 caixinha(s) nova(s)'), (await c.text('.import-summary')).slice(0, 160));
  await c.click('#view button', 'Enviar para a conta'); await c.sleep(1800);
  const debts = JSON.parse((await api('/debts')).body);
  R.check('ana: dívida do aparelho agora na conta', debts.length === 1 && debts[0].name === 'Cartão do aparelho', JSON.stringify(debts.map(d => d.name)));
  R.check('ana: pagamento do aparelho importado', JSON.parse((await api('/payments')).body).items.length === 1);
  const sv1 = JSON.parse((await api('/savings')).body);
  R.check('ana: caixinha do aparelho agora na conta', sv1.goals.length === 1 && sv1.goals[0].name === 'Reserva de emergência' && sv1.totalCents === 20000, JSON.stringify({ g: sv1.goals.length, t: sv1.totalCents }));
  await c.click('#view button', 'Enviar dados deste aparelho'); await c.sleep(1500);
  R.check('ana: reenviar não duplica', (await c.text('#view')).includes('0 dívida(s) nova(s), 1 já na conta') && (await c.text('#view')).includes('0 pagamento(s) novo(s), 1 já registrados') && (await c.text('#view')).includes('0 caixinha(s) nova(s), 1 já na conta'), (await c.text('.import-summary')).slice(0, 160));

  // 4. Cadastro, edição (ETag) e pagamento na conta pela interface.
  await c.nav(base + '#debts', 2500);
  await c.click('.topbar .btn-primary', 'Nova dívida'); await c.sleep(300);
  await c.fill('dialog input[name=name]', 'Conta de água'); await c.fill('dialog input[name=balance]', '300'); await c.fill('dialog input[name=minimum]', '100'); await c.ev(`document.querySelector('dialog input[name=unknown]').click(); true`); await c.fill('dialog input[name=day]', '5');
  await c.ev(`document.querySelector('dialog input[name=essential]').click(); true`);
  await c.click('dialog button[type=submit]'); await c.sleep(1200);
  const water = JSON.parse((await api('/debts')).body).find(d => d.name === 'Conta de água');
  R.check('ana: nova dívida salva na conta, taxa nula e essencial', !!water && water.monthlyRate === null && water.essentialRisk === true, JSON.stringify(water));
  await c.ev(`[...document.querySelectorAll('.debt-card')].find(x=>x.innerText.includes('Conta de água')).querySelector('.btn-secondary').click(); true`); await c.sleep(300);
  await c.click('dialog button', 'Editar'); await c.sleep(300); await c.fill('dialog input[name=balance]', '280'); await c.click('dialog button[type=submit]'); await c.sleep(1200);
  const edited = JSON.parse((await api('/debts/' + water.id)).body);
  R.check('ana: edição pela interface usa PATCH com versão', edited.balanceCents === 28000 && edited.version === 2, JSON.stringify({ b: edited.balanceCents, v: edited.version }));
  await c.ev(`[...document.querySelectorAll('.debt-card')].find(x=>x.innerText.includes('Conta de água')).querySelector('.btn-primary').click(); true`); await c.sleep(300);
  await c.fill('dialog input[name=amount]', '100'); await c.click('dialog button[type=submit]'); await c.sleep(1500);
  const pays = JSON.parse((await api('/payments')).body).items;
  R.check('ana: pagamento registrado na conta', pays.length === 2);
  R.check('ana: registro não altera o saldo na conta', JSON.parse((await api('/debts/' + water.id)).body).balanceCents === 28000);
  // Ajuste de saldo pela interface: muda o saldo, confirma hoje, vai para o histórico e não vira pagamento.
  await c.ev(`[...document.querySelectorAll('.debt-card')].find(x=>x.innerText.includes('Conta de água')).querySelector('.btn-secondary').click(); true`); await c.sleep(300);
  await c.click('dialog button', 'Ajustar saldo'); await c.sleep(300); await c.fill('dialog input[name=adjust]', '320'); await c.click('dialog button[type=submit]'); await c.sleep(1500);
  const adjusted = JSON.parse((await api('/debts/' + water.id)).body), adjs = JSON.parse((await api('/balance-adjustments')).body);
  const hoje = await c.ev(`(()=>{const n=new Date();return n.getFullYear()+'-'+String(n.getMonth()+1).padStart(2,'0')+'-'+String(n.getDate()).padStart(2,'0')})()`);
  R.check('ana: ajuste pela interface muda o saldo e confirma hoje', adjusted.balanceCents === 32000 && adjusted.confirmedAt === hoje && adjusted.version === 3, JSON.stringify({ b: adjusted.balanceCents, c: adjusted.confirmedAt, v: adjusted.version }));
  R.check('ana: ajuste gravado no histórico da conta', adjs.length === 1 && adjs[0].deltaCents === 4000 && adjs[0].debtId === water.id, JSON.stringify(adjs));
  R.check('ana: ajuste não vira pagamento', JSON.parse((await api('/payments')).body).items.length === 2);
  await c.send('Page.reload'); await c.sleep(2500); await c.nav(base + '#debts', 2000);
  R.check('ana: histórico mostra o ajuste depois de recarregar', (await c.text('#view')).includes('ajuste de saldo'));
  await c.ev(`[...document.querySelectorAll('#view .list-row')].find(x=>x.innerText.includes('ajuste de saldo (não é pagamento)')).querySelector('button').click(); true`); await c.sleep(300);
  R.check('ana: desfazer ajuste pede confirmação no app', (await c.text('#dlg-title')) === 'Desfazer este ajuste?');
  await c.click('#confirm-yes'); await c.sleep(1500);
  const undone = JSON.parse((await api('/debts/' + water.id)).body), adjsAfter = JSON.parse((await api('/balance-adjustments')).body);
  R.check('ana: desfazer volta ao saldo e à confirmação de antes', undone.balanceCents === 28000 && undone.confirmedAt === null && undone.version === 4, JSON.stringify({ b: undone.balanceCents, c: undone.confirmedAt, v: undone.version }));
  R.check('ana: reversão ligada ao ajuste original', adjsAfter.length === 2 && adjsAfter[0].source === 'REVERSAL' && adjsAfter[0].reversesId === adjs[0].id && adjsAfter[1].status === 'REVERSED', JSON.stringify(adjsAfter.map(x => [x.source, x.status])));
  R.check('ana: histórico mostra o ajuste como desfeito', (await c.text('#view')).includes('ajuste desfeito (o saldo voltou)') && (await c.text('#view')).includes('ajuste de saldo, desfeito'));
  const anaAdjustmentId = adjs[0].id;
  await c.nav(base + '#plan', 2500); await c.click('#view button', 'Guardar versão na conta'); await c.sleep(1200);
  R.check('ana: versão do plano guardada', JSON.parse((await api('/plans/current')).body).version === 1);
  await c.click('#view button', 'Explicar'); await c.sleep(1200);
  const expl = await c.text('#view');
  R.check('ana: explicação do servidor com números do cálculo', expl.includes('Explicação calculada no servidor') && /Com R\$\s?[\d.,]+ por mês/.test(expl.replace(/\u00a0/g, ' ')), '');
  R.check('ana: explicação diz que a IA não está configurada', expl.includes('Assistente de IA não configurado'));
  await c.nav(base + '#home', 1200); await c.nav(base + '#accounts', 2000);
  const acc = await c.text('#view');
  R.check('ana: conexões mostram estado real do servidor', acc.includes('Conexões na sua conta') && acc.includes('Nenhum provedor configurado'));
  R.check('ana: sem provedor, nenhum botão de conectar banco', !acc.includes('Conectar via'));
  const anaDebtId = water.id, anaPaymentId = pays[0].id;

  // 4b. Guardar e investir na conta pela interface.
  await c.nav(base + '#save', 2500);
  R.check('ana: tela Guardar usa a conta', (await c.text('#view .badge')).includes('Na sua conta') && (await c.text('#view')).includes('Reserva de emergência'));
  await c.ev(`document.querySelector('#view details.disclose').open = true; true`);
  await c.fill('input[name=goalName]', 'Viagem'); await c.fill('select[name=goalKind]', 'objetivo'); await c.fill('input[name=goalTarget]', '3000');
  await c.click('#view button[type=submit]', 'Criar caixinha'); await c.sleep(800);
  const sv2 = JSON.parse((await api('/savings')).body), trip = sv2.goals.find(g => g.name === 'Viagem');
  R.check('ana: caixinha criada na conta', !!trip && trip.kind === 'objetivo' && trip.targetCents === 300000, JSON.stringify(trip));
  await c.fill('select[name=moveGoal]', trip.id); await c.fill('input[name=moveAmount]', '450');
  await c.click('#view button[type=submit]', 'Registrar guardado'); await c.sleep(900);
  await c.click('#view .seg button', 'Retirar'); await c.fill('input[name=moveAmount]', '999'); await c.click('#view button[type=submit]', 'Registrar retirada'); await c.sleep(600);
  const sv3 = JSON.parse((await api('/savings')).body);
  R.check('ana: guardado registrado na conta e retirada a mais recusada', sv3.goals.find(g => g.id === trip.id).savedCents === 45000 && sv3.totalCents === 65000 && (await c.text('#view')).includes('Não dá para retirar mais'), JSON.stringify({ t: sv3.totalCents }));
  await c.nav('about:blank', 300); await c.nav(base + '#save', 3500);
  R.check('ana: caixinhas da conta aparecem depois de recarregar', (await c.text('.grid-4 .stat .value')).includes('650,00'), await c.text('.grid-4 .stat .value'));
  await c.ev(`[...document.querySelectorAll('#view .list-row')].find(r=>r.innerText.includes('Viagem')).querySelector('button').click(); true`); await c.sleep(900);
  R.check('ana: desfazer movimento na conta', JSON.parse((await api('/savings')).body).totalCents === 20000);
  await c.fill('input[name=simMonthly]', '500'); await c.fill('input[name=simRate]', '0.9'); await c.fill('input[name=simMonths]', '36');
  await c.click('#view button', 'Salvar como meu plano de guardar'); await c.sleep(800);
  const plan = JSON.parse((await api('/savings')).body).plan;
  R.check('ana: plano de guardar salvo na conta', plan.monthlyCents === 50000 && plan.monthlyRate === 0.9 && plan.months === 36, JSON.stringify(plan));
  const anaGoalId = trip.id;

  // 5. Sair e entrar como Bruno: isolamento real entre contas.
  await c.nav(base + '#home', 2500); await c.click('.topbar button', 'Sair'); await c.sleep(3500);
  R.check('logout: voltou ao app sem sessão', (await c.ev('location.host')) === '127.0.0.1:4200' && !(await token()));
  R.check('logout: botão Entrar visível', (await c.text('.topbar')).includes('Entrar'));
  await login('bruno');
  R.check('bruno: autenticado', !!(await token()) && (await c.text('.crumb')).includes('Bruno'));
  await api('/data', { method: 'DELETE', body: JSON.stringify({ confirmation: 'APAGAR MEUS DADOS' }) });
  R.check('bruno: não vê dívidas de Ana', JSON.parse((await api('/debts')).body).length === 0);
  R.check('bruno: GET dívida de Ana = 404', (await api('/debts/' + anaDebtId)).status === 404);
  R.check('bruno: PATCH dívida de Ana = 404', (await api('/debts/' + anaDebtId, { method: 'PATCH', headers: { 'If-Match': '"2"' }, body: JSON.stringify({ creditor: 'x', name: 'x', balanceCents: 1, minimumCents: 1, dueDay: 1, essentialRisk: false }) })).status === 404);
  R.check('bruno: reverter pagamento de Ana = 404', (await api('/payments/' + anaPaymentId + '/reversal', { method: 'POST' })).status === 404);
  R.check('bruno: não vê ajustes de Ana', JSON.parse((await api('/balance-adjustments')).body).length === 0);
  R.check('bruno: ajustar dívida de Ana = 404', (await api('/debts/' + anaDebtId + '/balance-adjustments', { method: 'POST', headers: { 'If-Match': '"3"', 'Idempotency-Key': 'bruno-tenta' }, body: JSON.stringify({ newBalanceCents: 1 }) })).status === 404);
  R.check('bruno: desfazer ajuste de Ana = 404', (await api('/balance-adjustments/' + anaAdjustmentId + '/reversal', { method: 'POST' })).status === 404);
  R.check('bruno: exportação sem dados de Ana', !(await api('/data/export')).body.includes('Conta de água'));
  R.check('bruno: não vê caixinhas de Ana', JSON.parse((await api('/savings')).body).goals.length === 0);
  R.check('bruno: guardar na caixinha de Ana = 404', (await api('/savings/goals/' + anaGoalId + '/moves', { method: 'POST', headers: { 'Idempotency-Key': 'bruno-guarda' }, body: JSON.stringify({ amountCents: 100, movedOn: hoje }) })).status === 404);
  R.check('bruno: excluir caixinha de Ana = 404', (await api('/savings/goals/' + anaGoalId, { method: 'DELETE' })).status === 404);
  await c.nav(base + '#debts', 2500);
  R.check('bruno: tela de dívidas sem dados de Ana', !(await c.text('#view')).includes('Conta de água'));
  R.check('token inválido = 401', (await c.ev(`fetch('/api/v1/debts',{headers:{Authorization:'Bearer abc.def.ghi'}}).then(r=>r.status)`)) === 401);
} catch (e) { R.error(e); }
c.close(); process.exit(R.print() ? 1 : 0);
