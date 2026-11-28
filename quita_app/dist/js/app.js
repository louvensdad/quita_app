/* Quita · núcleo do app: estado, navegação, ações, atalhos e atualização ao vivo */
(function (root) {
  'use strict';
  const U = root.QuitaUI, Mo = root.QuitaModel, E = root.QuitaEngine, St = root.QuitaStore, V = root.QuitaViews, F = root.QuitaFlows;
  const { esc, $, $$, icon } = U;
  const money = Mo.money;
  const uid = () => Date.now() * 1000 + Math.floor(Math.random() * 1000);

  const PAGES = {
    home: ['Hoje', 'home'], debts: ['Dívidas', 'debts'], plan: ['Plano', 'plan'], lab: ['Simular', 'lab'], negotiate: ['Negociar', 'negotiate'],
    calendar: ['Calendário', 'calendar'], budget: ['Orçamento', 'budget'], accounts: ['Conexões', 'link'], settings: ['Meu espaço', 'user']
  };
  const GROUPS = [['', ['home']], ['Organizar', ['debts', 'budget', 'calendar']], ['Decidir', ['plan', 'lab', 'negotiate']], ['Você', ['accounts', 'settings']]];

  const App = root.App = {
    s: null, d: null, page: 'home', storageOK: true, deferredInstall: null,
    ctx: { homeChart: 'line', debtFilter: 'active', scenario: null, neg: { id: null, cash: 0, entry: 0, installments: 12, parcel: 0 }, calOffset: 0, canInstall: false },
    now: () => new Date(),

    init() {
      const r = St.load(); this.s = r.state; this.page = PAGES[location.hash.slice(1)] ? location.hash.slice(1) : 'home';
      if (r.migrated) { this.s.onboarded = true; St.save(this.s); }
      this.resetScenario();
      this.shell(); this.bind(); this.render(true);
      if (!this.s.onboarded) F.wizard(true);
      if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost' || location.hostname === '127.0.0.1')) navigator.serviceWorker.register('sw.js').catch(() => { });
    },

    /* estado */
    persist() { this.storageOK = St.save(this.s); if (!this.storageOK) U.toast('O navegador não conseguiu salvar. Exporte seus dados antes de sair.'); },
    commit(fn, msg, opt) { fn(this.s); this.persist(); this.render(); if (msg) U.toast(msg, opt); },
    replace(ns, fn) { this.s = ns; if (fn) fn(this.s); this.persist(); this.resetScenario(); this.render(true); },
    resetScenario() { const s = this.s; this.ctx.scenario = { monthly: s.budget, extra: 0, method: s.method, events: [] }; },
    derive() {
      const s = this.s, now = this.now(), sim = E.simulate(s.debts, s.budget, s.method);
      this.d = { total: Mo.total(s), mins: Mo.minTotal(s), avail: Mo.available(s), margin: Mo.margin(s), sim, snow: s.method === 'snow' ? sim : E.simulate(s.debts, s.budget, 'snow'), aval: s.method === 'avalanche' ? sim : E.simulate(s.debts, s.budget, 'avalanche'), conf: Mo.confidence(s, now), alerts: Mo.alerts(s, now), unknown: Mo.unknownRates(s).length };
    },
    prefs() {
      const s = this.s; document.documentElement.dataset.theme = s.theme; document.body.dataset.privacy = s.privacy ? 'on' : 'off';
      const dark = s.theme === 'dark' || (s.theme === 'auto' && matchMedia('(prefers-color-scheme: dark)').matches);
      const m = $('meta[name="theme-color"]'); if (m) m.content = dark ? '#0c1e19' : '#153f35';
    },

    /* estrutura */
    shell() {
      const navItem = k => `<a class="nav-item" href="#${k}" data-nav="${k}">${icon(PAGES[k][1])}<span class="t">${PAGES[k][0]}</span><span class="count hide" data-count="${k}"></span></a>`;
      document.body.innerHTML = `<a class="skip" href="#main">Ir para o conteúdo</a>
        <div class="app"><aside class="sidebar" aria-label="Navegação principal"><a class="brand" href="#home" aria-label="Quita, início"><span class="mark">${U.markSvg()}</span><span><b>quita</b><small>Espaço para recomeçar</small></span></a>
          ${GROUPS.map(g => `${g[0] ? `<div class="nav-label">${g[0]}</div>` : ''}${g[1].map(navItem).join('')}`).join('')}
          <div class="sidebar-foot"><div class="privacy-note">${icon('shield')}<span>Seus dados ficam só neste aparelho. Nada é enviado a servidores.</span></div></div></aside>
          <div class="main"><header class="topbar" id="topbar"><a class="m-brand" href="#home" aria-label="Quita, início"><span class="mark">${U.markSvg()}</span>quita</a><span class="crumb" id="crumb"></span>
            <div class="actions"><button class="btn btn-secondary btn-sm hide-m" type="button" data-act="palette" aria-label="Buscar ou ir para (Ctrl K)">${icon('search')}Buscar <span class="kbd">Ctrl K</span></button><button class="btn btn-secondary btn-icon" type="button" data-act="privacy-toggle" id="eye" aria-label="Alternar modo discreto" style="width:40px;min-height:40px">${icon('eye')}</button><button class="btn btn-primary hide-m" type="button" data-act="new-debt">${icon('plus')}Nova dívida</button></div></header>
          <main id="main" tabindex="-1"><div class="page" id="view"></div></main></div></div>
        <nav class="tabbar" aria-label="Navegação"><button type="button" data-go="home" data-tab="home">${icon('home')}Hoje</button><button type="button" data-go="debts" data-tab="debts">${icon('debts')}Dívidas</button><button type="button" class="fab" data-act="fab" aria-label="Ações rápidas"><span class="circle">${icon('plus')}</span></button><button type="button" data-go="plan" data-tab="plan">${icon('plan')}Plano</button><button type="button" data-act="more" data-tab="more">${icon('more')}Mais</button></nav>
        <dialog id="modal" class="dlg"></dialog><div id="toast-zone" role="status" aria-live="polite"></div>`;
    },

    render(nav) {
      this.derive(); this.prefs();
      const s = this.s, p = this.page, view = $('#view');
      view.className = 'page' + (nav ? ' enter' : '');
      view.innerHTML = (!this.storageOK ? `<div class="callout callout-danger" role="alert">${icon('alert')}<div><b>Seus dados não foram salvos</b><p>O navegador recusou o armazenamento. Exporte uma cópia antes de sair.</p><button class="btn btn-secondary btn-sm" type="button" data-act="export">Exportar agora</button></div></div>` : '') + V[p](s, this.d, { ...this.ctx, now: this.now() });
      U.bindCharts(view);
      $$('[data-nav]').forEach(a => { if (a.dataset.nav === p) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
      $$('[data-tab]').forEach(b => { const on = b.dataset.tab === p || (b.dataset.tab === 'more' && !['home', 'debts', 'plan'].includes(p)); if (on) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current'); });
      const n = this.d.alerts.filter(a => a.level !== 'info').length, c = $('[data-count="home"]'); if (c) { c.textContent = n; c.classList.toggle('hide', !n); }
      $('#crumb').textContent = `${s.name || 'Meu espaço'}  /  ${PAGES[p][0]}`;
      document.title = `${PAGES[p][0]} · Quita`;
      const eye = $('#eye'); if (eye) eye.innerHTML = icon(s.privacy ? 'eyeOff' : 'eye');
      if (nav) { window.scrollTo({ top: 0 }); const h = $('h1', view); if (h) { h.tabIndex = -1; h.focus({ preventScroll: true }); } }
    },
    go(p) { if (!PAGES[p]) p = 'home'; this.page = p; if (location.hash.slice(1) !== p) history.pushState(null, '', '#' + p); U.close(); this.render(true); },

    /* ações */
    act(name, d) {
      const s = this.s, id = d.id !== undefined ? +d.id : undefined, now = this.now();
      switch (name) {
        case 'close': U.close(); break;
        case 'palette': F.palette(); break;
        case 'pay': { U.close(); F.paymentModal(id, d.amount ? +d.amount : 0); break; }
        case 'pay-any': this.payPicker(); break;
        case 'new-debt': U.close(); F.debtModal(); break;
        case 'edit': U.close(); F.debtModal(id); break;
        case 'detail': U.close(); F.detailModal(id); break;
        case 'adjust': U.close(); F.adjustModal(id); break;
        case 'undo': F.undo(id, false); break;
        case 'tight': U.close(); F.tightModal(); break;
        case 'wizard': F.wizard(true); break;
        case 'filter': this.ctx.debtFilter = d.v; this.render(); break;
        case 'home-chart': this.ctx.homeChart = d.v; this.render(); break;
        case 'strategy': this.commit(x => { x.method = d.v; }, 'Estratégia atualizada.'); break;
        case 'save-plan': { const n = parseFloat($('#plan-budget').value); if (!(n >= 0 && n <= 1e8)) return U.toast('Informe um valor entre 0 e 100 milhões.'); this.commit(x => { x.budget = Mo.r2(n); }, 'Plano recalculado.'); break; }
        case 'plan-available': U.close(); this.commit(x => { x.budget = Mo.available(x); }, 'Plano ajustado para o que está disponível.'); break;
        case 'confirm-balance': this.commit(x => { x.debts.find(q => q.id === id).confirmedAt = Mo.isoDate(now); }, 'Saldo confirmado hoje.'); U.close(); break;
        case 'delete': { const dd = s.debts.find(q => q.id === id); if (!dd) break; U.confirm({ title: 'Excluir esta dívida?', text: `${dd.name} sai do plano. Os registros já feitos continuam no histórico.`, label: 'Excluir dívida', danger: true, backup: true, onYes: () => this.commit(x => { x.debts = x.debts.filter(q => q.id !== id); }, 'Dívida excluída do plano.') }); break; }
        case 'goto-neg': if (id) this.ctx.neg.id = id; this.go('negotiate'); break;
        case 'privacy-toggle': this.commit(x => { x.privacy = !x.privacy; }); break;
        case 'theme': this.commit(x => { x.theme = d.v; }); break;
        case 'theme-cycle': this.commit(x => { x.theme = { auto: 'light', light: 'dark', dark: 'auto' }[x.theme]; }, null); U.toast('Tema: ' + { auto: 'automático', light: 'claro', dark: 'escuro' }[this.s.theme]); break;
        case 'print': if (this.page !== 'plan') { this.go('plan'); setTimeout(() => window.print(), 250); } else window.print(); break;
        case 'export': this.exportData(); break;
        case 'install': if (this.deferredInstall) { this.deferredInstall.prompt(); this.deferredInstall = null; this.ctx.canInstall = false; } break;
        case 'start-empty': U.confirm({ title: 'Começar com seus números?', text: 'Isto remove as dívidas de exemplo, o orçamento e o histórico atuais.', label: 'Começar meu plano', backup: true, onYes: () => { this.replace(St.blank({ name: s.name, theme: s.theme, privacy: s.privacy })); this.go('budget'); U.toast('Seu espaço está pronto. Comece pelo orçamento.'); } }); break;
        case 'restore-demo': U.confirm({ title: 'Restaurar os exemplos?', text: 'Isso substitui os seus dados atuais.', label: 'Restaurar exemplos', backup: true, onYes: () => { const n = St.defaults(); n.onboarded = true; n.theme = s.theme; this.replace(n); this.go('home'); U.toast('Demonstração restaurada.'); } }); break;
        case 'erase': U.confirm({ title: 'Apagar os dados deste navegador?', text: 'Dívidas, pagamentos e cenários serão removidos. Cópias que você exportou não são apagadas.', label: 'Apagar dados', danger: true, backup: true, onYes: () => { St.eraseAll(); const n = St.blank({ name: 'Meu espaço' }); this.replace(n); this.go('settings'); U.toast('Dados deste navegador apagados.'); } }); break;
        case 'cal': this.ctx.calOffset += +d.v; this.render(); break;
        case 'ics': { const csv = Mo.ics(s, now, { values: !!($('#ics-values') || {}).checked }); this.download('quita-vencimentos.ics', csv, 'text/calendar'); U.toast('Arquivo de lembretes preparado. Abra-o no seu app de agenda.'); break; }
        case 'preset': { const P = [{ kind: 'in', amount: 200, from: 1, len: 3 }, { kind: 'out', amount: 400, from: 1, len: 1 }, { kind: 'in', amount: 100, from: 1, len: 600 }, { kind: 'out', amount: 500, from: 2, len: 2 }][id]; if (P && this.ctx.scenario.events.length < 8) this.ctx.scenario.events.push({ id: uid(), ...P }); this.render(); break; }
        case 'add-event': if (this.ctx.scenario.events.length < 8) this.ctx.scenario.events.push({ id: uid(), kind: 'in', amount: 200, from: 1, len: 3 }); this.render(); break;
        case 'del-event': this.ctx.scenario.events = this.ctx.scenario.events.filter(e => e.id !== id); this.render(); break;
        case 'reset-scenario': this.resetScenario(); this.render(); break;
        case 'apply-scenario': { const sc = this.ctx.scenario; this.commit(x => { x.budget = Mo.r2(sc.monthly); x.method = sc.method; }, 'Valor mensal e estratégia atualizados. Saldos preservados.'); break; }
        case 'save-scenario': { const sc = this.ctx.scenario; if (s.scenarios.length >= 20) return U.toast('Apague um cenário guardado para salvar outro.'); this.commit(x => { x.scenarios.push({ id: uid(), name: 'Cenário ' + (x.scenarios.length + 1) + ' · ' + money(sc.monthly), monthly: sc.monthly, method: sc.method, extra: sc.extra, events: sc.events.map(e => ({ label: e.kind === 'in' ? 'Entrada extra' : 'Saída', amount: (e.kind === 'out' ? -1 : 1) * e.amount, from: e.from, to: e.from + e.len - 1 })) }); }, 'Cenário guardado neste aparelho.'); break; }
        case 'load-scenario': { const x = s.scenarios.find(q => q.id === id); if (x) { this.ctx.scenario = { monthly: x.monthly, extra: x.extra, method: x.method, events: x.events.map(e => ({ id: uid(), kind: e.amount < 0 ? 'out' : 'in', amount: Math.abs(e.amount), from: e.from, len: e.to - e.from + 1 })) }; this.render(); U.toast('Cenário carregado.'); } break; }
        case 'del-scenario': this.commit(x => { x.scenarios = x.scenarios.filter(q => q.id !== id); }, 'Cenário apagado.'); break;
        case 'copy-msg': this.copy($('#neg-msg').value); break;
        case 'regen-msg': { const dd = s.debts.find(q => q.id === this.ctx.neg.id); if (dd) $('#neg-msg').value = V.negMessage(dd, this.ctx.neg); break; }
        case 'use-available': { const f = $('#budget-form'); f.elements.budget.value = Math.max(0, (+f.elements.income.value || 0) - (+f.elements.expenses.value || 0) - (+f.elements.reserve.value || 0)).toFixed(2); this.liveBudget(); U.toast('Valor preenchido. Salve para atualizar o plano.'); break; }
        case 'fab': U.open('O que você quer fazer?', `<div class="stack"><button class="choice" type="button" data-act="pay-any"><b>Registrar um pagamento</b><span>Anote o que você acabou de pagar.</span></button><button class="choice" type="button" data-act="new-debt"><b>Cadastrar uma dívida</b><span>Uma de cada vez, sem pressa.</span></button><button class="choice" type="button" data-act="tight"><b>Este mês está apertado</b><span>Veja uma ordem de pagamento possível.</span></button></div>`); break;
        case 'more': U.open('Mais', `<div class="stack">${['lab', 'negotiate', 'calendar', 'budget', 'accounts', 'settings'].map(k => `<button class="choice" type="button" data-go="${k}" style="grid-template-columns:auto 1fr;align-items:center;gap:12px"><span class="avatar">${icon(PAGES[k][1])}</span><b>${PAGES[k][0]}</b></button>`).join('')}</div><div class="row-wrap"><button class="btn btn-secondary" type="button" data-act="theme-cycle">Alternar tema</button></div>`); break;
        default: break;
      }
    },
    payPicker() {
      const ds = E.active(this.s.debts);
      if (!ds.length) return U.toast('Não há dívidas em andamento para registrar.');
      if (ds.length === 1) { U.close(); return F.paymentModal(ds[0].id, 0); }
      U.open('Qual dívida você pagou?', `<div class="list">${ds.map(x => `<button class="choice" type="button" data-act="pay" data-id="${x.id}" style="margin-bottom:8px"><b>${esc(x.name)}</b><span>${esc(money(x.balance))} · parcela ${esc(money(x.minimum))}</span></button>`).join('')}</div>`);
    },

    /* utilidades */
    download(name, text, type) { const u = URL.createObjectURL(new Blob([text], { type: type + ';charset=utf-8' })); const a = document.createElement('a'); a.href = u; a.download = name; document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(u), 1500); },
    exportData() { this.download(`quita-meu-plano-${Mo.isoDate(this.now())}.json`, St.toJSON(this.s), 'application/json'); U.toast('Cópia preparada. Guarde o arquivo em um lugar seguro.'); },
    async copy(text) { try { await navigator.clipboard.writeText(text); U.toast('Mensagem copiada.'); } catch { const t = $('#neg-msg'); t.select(); document.execCommand('copy'); U.toast('Mensagem copiada.'); } },

    /* atualização ao vivo (sem perder o foco) */
    liveLab() {
      const sc = this.ctx.scenario, g = id => parseFloat(($(id) || {}).value);
      const m = g('#s-monthly'), x = g('#s-extra');
      sc.monthly = Number.isFinite(m) ? Math.min(Math.max(m, 0), 1e7) : 0; sc.extra = Number.isFinite(x) ? Math.min(Math.max(x, 0), 1e7) : 0; sc.method = $('#s-method').value;
      $('#lab-result').innerHTML = V.labResult(this.s, this.d, sc, this.now()); U.bindCharts($('#lab-result'));
    },
    liveNeg(changedDebt) {
      const n = this.ctx.neg, g = id => parseFloat(($(id) || {}).value) || 0;
      n.id = +$('#n-debt').value; n.cash = Math.max(0, g('#n-cash')); n.entry = Math.max(0, g('#n-entry')); n.installments = Math.min(600, Math.max(1, parseInt($('#n-count').value, 10) || 1)); n.parcel = Math.max(0, g('#n-parcel'));
      if (changedDebt) { const dd = this.s.debts.find(q => q.id === n.id); if (dd) $('#neg-msg').value = V.negMessage(dd, n); }
      $('#neg-result').innerHTML = V.negResult(this.s, this.d, n);
    },
    liveBudget() { const f = $('#budget-form'), v = k => Math.max(0, parseFloat(f.elements[k].value) || 0); $('#budget-preview').innerHTML = V.budgetPreview({ income: v('income'), expenses: v('expenses'), reserve: v('reserve'), budget: v('budget') }); },
    liveHyp(el) {
      const v = Math.min(100, Math.max(0, parseFloat(el.value) || 0)); this.s.unknownRate = v; St.save(this.s);
      const h = E.simulate(this.s.debts, this.s.budget, this.s.method, { unknownRate: v });
      $('#hyp-label').textContent = `Se a taxa for ${v.toLocaleString('pt-BR')}%`; $('#hyp-months').textContent = h.ok ? h.months + ' meses' : 'Sem previsão'; $('#hyp-int').textContent = h.ok ? money(h.interest) + ' de juros' : '';
    },
    liveVar(el) {
      const vals = el.value.split(/[;,\s]+/).map(x => parseFloat(x.replace(',', '.'))).filter(n => Number.isFinite(n) && n >= 0), out = $('#var-result');
      if (vals.length < 2) { out.textContent = 'Digite pelo menos dois meses para ver a média e a menor renda.'; return; }
      const avg = vals.reduce((a, b) => a + b, 0) / vals.length, min = Math.min(...vals);
      out.innerHTML = `<div class="stack"><div>Média de ${vals.length} meses: <b>${esc(money(avg))}</b>. Menor renda: <b>${esc(money(min))}</b>.</div><div class="row-wrap"><button type="button" class="btn btn-secondary btn-sm" data-fill="${avg.toFixed(2)}">Usar a média</button><button type="button" class="btn btn-secondary btn-sm" data-fill="${min.toFixed(2)}">Usar a menor</button></div><div class="muted">Para planejar com segurança, prefira um valor que você consegue cumprir nos meses mais fracos.</div></div>`;
    },

    bind() {
      document.addEventListener('click', e => {
        const f = e.target.closest('[data-fill]'); if (f) { const i = $('#budget-form [name=income]'); if (i) { i.value = f.dataset.fill; this.liveBudget(); U.toast('Renda preenchida. Salve o orçamento para aplicar.'); } return; }
        const g = e.target.closest('[data-go]'); if (g) { e.preventDefault(); this.go(g.dataset.go); return; }
        const a = e.target.closest('[data-act]'); if (a && a.tagName !== 'INPUT') { e.preventDefault(); this.act(a.dataset.act, a.dataset); }
      });
      document.addEventListener('change', e => { if (e.target.matches('input[data-act="privacy-toggle"]')) this.act('privacy-toggle', {}); if (e.target.id === 'import') { F.importFile(e.target.files[0]); e.target.value = ''; } });
      document.addEventListener('input', e => {
        const t = e.target, l = t.dataset && t.dataset.live;
        if (l === 'lab') this.liveLab(); else if (l === 'neg') this.liveNeg(t.id === 'n-debt'); else if (l === 'budget') this.liveBudget(); else if (l === 'hyp') this.liveHyp(t); else if (l === 'varincome') this.liveVar(t);
        else if (t.dataset && t.dataset.evF) {
          const row = t.closest('[data-ev]'), ev = this.ctx.scenario.events.find(q => q.id === +row.dataset.ev); if (!ev) return;
          const k = t.dataset.evF, v = k === 'kind' ? t.value : parseFloat(t.value); ev[k] = k === 'kind' ? v : (Number.isFinite(v) ? Math.max(k === 'amount' ? 0 : 1, Math.min(k === 'amount' ? 1e7 : 600, k === 'amount' ? v : Math.round(v))) : (k === 'amount' ? 0 : 1)); this.liveLab();
        }
      });
      document.addEventListener('submit', e => {
        const f = e.target;
        if (f.id === 'budget-form') {
          e.preventDefault(); const v = k => parseFloat(f.elements[k].value);
          if (['income', 'expenses', 'reserve', 'budget'].some(k => !(v(k) >= 0 && v(k) <= 1e8))) return U.toast('Revise os valores: use números positivos.');
          const day = f.elements.incomeDay.value === '' ? null : parseInt(f.elements.incomeDay.value, 10); if (day !== null && !(day >= 1 && day <= 31)) return U.toast('O dia de recebimento vai de 1 a 31.');
          this.commit(x => { ['income', 'expenses', 'reserve', 'budget'].forEach(k => { x[k] = Mo.r2(v(k)); }); x.incomeDay = day; }, 'Orçamento salvo. Seu plano foi atualizado.');
        } else if (f.id === 'profile-form') { e.preventDefault(); const n = f.elements.name.value.trim().slice(0, 60); if (!n) return U.toast('Informe seu nome.'); this.commit(x => { x.name = n; }, 'Seu espaço foi atualizado.'); }
      });
      document.addEventListener('keydown', e => {
        if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); F.palette(); return; }
        const tag = (e.target.tagName || '').toLowerCase(); if (['input', 'textarea', 'select'].includes(tag) || e.target.isContentEditable || e.ctrlKey || e.metaKey || e.altKey) return;
        if (e.key.toLowerCase() === 'p' && !$('#modal').open) this.act('privacy-toggle', {});
      });
      $('#modal').addEventListener('click', e => { if (e.target === e.currentTarget) { const r = e.currentTarget.getBoundingClientRect(); if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) U.close(); } });
      $('#modal').addEventListener('close', () => { if (!this.s.onboarded) { this.s.onboarded = true; St.save(this.s); } });
      window.addEventListener('popstate', () => { const p = location.hash.slice(1); if (PAGES[p] && p !== this.page) { this.page = p; U.close(); this.render(true); } });
      window.addEventListener('hashchange', () => { const p = location.hash.slice(1); if (PAGES[p] && p !== this.page) { this.page = p; this.render(true); } });
      window.addEventListener('scroll', () => $('#topbar').classList.toggle('scrolled', window.scrollY > 4), { passive: true });
      window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); this.deferredInstall = e; this.ctx.canInstall = true; if (this.page === 'settings') this.render(); });
      matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => this.prefs());
    }
  };
  document.addEventListener('DOMContentLoaded', () => App.init());
})(window);
