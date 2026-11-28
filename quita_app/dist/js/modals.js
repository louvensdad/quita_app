/* Quita · fluxos em diálogo: dívida, pagamento, detalhes, ajuste, mês apertado, introdução e busca rápida */
(function (root) {
  'use strict';
  const U = root.QuitaUI, Mo = root.QuitaModel, E = root.QuitaEngine, St = root.QuitaStore;
  const { esc, M, num, pct, icon, $ } = U;
  const money = Mo.money;
  const F = root.QuitaFlows = {};
  const App = () => root.App;
  const uid = () => Date.now() * 1000 + Math.floor(Math.random() * 1000);
  const todayBR = d => `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}/${d.getFullYear()}`;
  const field = (label, input, hint = '') => `<label class="field">${label}${input}${hint ? `<small>${hint}</small>` : ''}</label>`;
  const brl = (name, val, extra = '') => `<div class="input-group"><span class="affix">R$</span><input class="input" name="${name}" type="number" min="0" max="100000000" step="0.01" value="${val}" inputmode="decimal" ${extra}></div>`;
  const r2 = Mo.r2;
  const nz = v => { const n = parseFloat(v); return Number.isFinite(n) ? n : NaN; };

  /* ── dívida: criar e editar ────────────────────────────── */
  F.debtModal = id => {
    const a = App(), s = a.s, d = s.debts.find(x => x.id === id) || { name: '', balance: '', rate: '', minimum: '', day: 10, essential: false, confirmedAt: null };
    const unknown = id && !E.known(d), n = Mo.daysSince(d.confirmedAt, a.now());
    U.open(id ? 'Editar dívida' : 'Uma dívida de cada vez', `<form id="debt-form" class="stack" novalidate>
      ${field('Nome da dívida', `<input class="input" name="name" maxlength="80" placeholder="Ex.: Cartão PicPay" value="${esc(d.name)}" required autocomplete="off">`)}
      <div class="form-grid">${field('Saldo atual', brl('balance', d.balance, 'required'), id ? 'Se mudar o saldo, registramos um ajuste. Ajuste não é pagamento.' : 'Valor que o credor cobra hoje.')}${field('Parcela mensal', brl('minimum', d.minimum, 'required'))}
        ${field('Taxa de juros ao mês', `<div class="input-group suffix"><input class="input" name="rate" type="number" min="0" max="100" step="0.01" value="${unknown ? '' : d.rate}" inputmode="decimal" ${unknown ? 'disabled' : ''}><span class="affix">% a.m.</span></div>`)}${field('Dia do vencimento', `<input class="input" name="day" type="number" min="1" max="31" step="1" value="${d.day}" required inputmode="numeric">`, 'Dia 29 a 31 vale o último dia dos meses menores.')}</div>
      <label class="check"><input type="checkbox" name="unknown" ${unknown ? 'checked' : ''}><span><b>Não sei a taxa</b><br><span class="muted">Taxa não informada não é zero. A previsão fica marcada como otimista até você completar.</span></span></label>
      <details class="disclose"><summary>Calcular a taxa pela parcela</summary><div class="stack" style="padding-top:4px"><p>Use uma compra parcelada ou um acordo: informe o valor à vista, a parcela e quantas parcelas.</p><div class="form-grid">${field('Valor à vista ou financiado', `<div class="input-group"><span class="affix">R$</span><input class="input" id="c-pv" type="number" min="0" step="0.01" inputmode="decimal"></div>`)}${field('Valor da parcela', `<div class="input-group"><span class="affix">R$</span><input class="input" id="c-pmt" type="number" min="0" step="0.01" inputmode="decimal"></div>`)}${field('Número de parcelas', `<input class="input" id="c-n" type="number" min="1" max="600" step="1" inputmode="numeric">`)}</div><div class="row-wrap"><button class="btn btn-secondary btn-sm" type="button" id="c-go">Calcular</button><span id="c-out" class="muted" aria-live="polite"></span></div></div></details>
      <label class="check"><input type="checkbox" name="essential" ${d.essential ? 'checked' : ''}><span>Há risco ao essencial, como moradia ou serviço básico. <span class="muted">Esta dívida passa na frente nos dois planos.</span></span></label>
      <label class="check"><input type="checkbox" name="confirm" ${!id ? '' : n !== null && n <= Mo.STALE_DAYS ? 'checked' : ''}><span>Conferi este saldo com o credor hoje.${n !== null ? ` <span class="muted">Última confirmação há ${n} dia${n === 1 ? '' : 's'}.</span>` : ''}</span></label>
      <div class="dlg-foot"><button class="btn btn-primary" type="submit">${id ? 'Salvar alterações' : 'Adicionar ao meu plano'}</button><button class="btn btn-secondary" type="button" data-act="close">Cancelar</button></div></form>`);
    const f = $('#debt-form'), un = f.elements.unknown, rate = f.elements.rate;
    un.onchange = () => { rate.disabled = un.checked; if (un.checked) rate.value = ''; };
    $('#c-go').onclick = () => {
      const r = E.impliedRate(nz($('#c-pv').value), nz($('#c-pmt').value), parseInt($('#c-n').value, 10));
      const out = $('#c-out');
      if (r === null) { out.textContent = 'Preencha os três campos com valores válidos.'; return; }
      out.innerHTML = `Cerca de <b>${esc(pct(r))} ao mês</b>. <button type="button" class="btn btn-ghost btn-sm" id="c-use">Usar esta taxa</button>`;
      $('#c-use').onclick = () => { un.checked = false; rate.disabled = false; rate.value = r.toFixed(2); out.textContent = 'Taxa preenchida acima.'; };
    };
    f.onsubmit = e => {
      e.preventDefault();
      const name = f.elements.name.value.trim(), balance = nz(f.elements.balance.value), minimum = nz(f.elements.minimum.value), day = parseInt(f.elements.day.value, 10);
      const unk = f.elements.unknown.checked, rv = unk ? null : nz(f.elements.rate.value);
      if (!name) return U.toast('Informe o nome da dívida.');
      if (!(balance >= 0) || !(minimum >= 0) || !(day >= 1 && day <= 31) || (!unk && !(rv >= 0 && rv <= 100))) return U.toast('Confira os valores: use números e um dia entre 1 e 31.');
      const now = a.now(), iso = Mo.isoDate(now), confirmed = f.elements.confirm.checked;
      a.commit(st => {
        if (id) {
          const cur = st.debts.find(x => x.id === id), diff = r2(balance - cur.balance);
          if (Math.abs(diff) > 0.004) st.history.push({ paymentId: uid(), debtId: id, name: name, amount: diff, date: todayBR(now), iso, kind: 'adjustment' });
          Object.assign(cur, { name, balance: r2(balance), minimum: r2(minimum), rate: rv, day, essential: f.elements.essential.checked, confirmedAt: confirmed ? iso : cur.confirmedAt });
        } else st.debts.push({ id: uid(), name, balance: r2(balance), minimum: r2(minimum), rate: rv, day, essential: f.elements.essential.checked, confirmedAt: confirmed ? iso : null });
      }, id ? 'Dívida atualizada.' : 'Dívida adicionada. Seu plano foi recalculado.');
      U.close();
    };
  };

  /* ── pagamento ─────────────────────────────────────────── */
  F.paymentModal = (id, suggested) => {
    const a = App(), s = a.s, d = s.debts.find(x => x.id === id); if (!d) return;
    const def = Math.min(suggested > 0 ? suggested : (d.minimum || d.balance), d.balance), now = a.now();
    U.open('Mais um passo para a frente', `<p>Registrar pagamento de <b>${esc(d.name)}</b>.</p><div class="callout callout-soft">${icon('info')}<div><b>Registro manual</b><p>Saldo cadastrado de ${M(d.balance)}. Isto atualiza o seu plano. Não faz transferência bancária nem prova o pagamento.</p></div></div>
      <form id="pay-form" class="stack"><div class="form-grid">${field('Valor pago', brl('amount', def.toFixed(2), `max="${d.balance}" min="0.01" required`))}${field('Data do pagamento', `<input class="input" name="date" type="date" value="${Mo.isoDate(now)}" max="${Mo.isoDate(now)}" required>`)}</div><div class="dlg-foot"><button class="btn btn-primary" type="submit">Registrar pagamento</button><button class="btn btn-secondary" type="button" data-act="close">Cancelar</button></div></form>`);
    $('#pay-form').onsubmit = e => {
      e.preventDefault();
      const f = e.target, amount = nz(f.elements.amount.value), iso = f.elements.date.value;
      if (!(amount > 0) || amount > d.balance + 0.004 || !/^\d{4}-\d{2}-\d{2}$/.test(iso)) return U.toast('Confira o valor: ele precisa ser positivo e não passar do saldo.');
      const pid = uid(); let quit = false;
      a.commit(st => {
        const cur = st.debts.find(x => x.id === id), v = Math.min(r2(amount), cur.balance);
        cur.balance = r2(cur.balance - v); quit = cur.balance <= 0.005; if (quit) cur.balance = 0;
        st.paid = r2(st.paid + v);
        st.history.push({ paymentId: pid, debtId: id, name: cur.name, amount: v, date: iso.split('-').reverse().join('/'), iso, kind: 'payment' });
      }, quit ? 'Dívida quitada! A parcela dela pode ir para a próxima.' : 'Pagamento registrado. Seu plano foi atualizado.', { label: 'Desfazer', fn: () => F.undo(pid, true) });
      U.close();
    };
  };

  F.undo = (pid, silent) => {
    const a = App(), h = a.s.history.find(x => x.paymentId === pid); if (!h) return;
    const d = a.s.debts.find(x => x.id === h.debtId);
    if (!d) return U.toast('A dívida foi excluída. Importe uma cópia anterior para recuperar o cadastro.');
    const go = () => a.commit(st => {
      const cur = st.debts.find(x => x.id === h.debtId);
      if (h.kind === 'adjustment') cur.balance = Math.max(0, r2(cur.balance - h.amount));
      else { cur.balance = r2(cur.balance + h.amount); st.paid = Math.max(0, r2(st.paid - h.amount)); }
      st.history = st.history.filter(x => x.paymentId !== pid);
    }, 'Registro desfeito e saldo restaurado.');
    if (silent) go(); else U.confirm({ title: h.kind === 'adjustment' ? 'Desfazer este ajuste?' : 'Desfazer este pagamento?', text: h.kind === 'adjustment' ? `O saldo de ${d.name} volta ao valor anterior ao ajuste de ${money(Math.abs(h.amount))}.` : `${money(h.amount)} voltarão ao saldo de ${d.name}.`, label: 'Desfazer registro', onYes: go });
  };

  /* ── detalhes, ajuste e exclusão ───────────────────────── */
  F.detailModal = id => {
    const a = App(), s = a.s, d = s.debts.find(x => x.id === id); if (!d) return;
    const now = a.now(), g = E.diagnose([d])[0], ev = a.d.sim.events.find(e => e.id === id), mine = s.history.filter(h => h.debtId === id).slice(-5).reverse();
    const done = d.balance <= 0.005;
    U.open(d.name, `<div class="row-wrap">${root.QuitaViews ? '' : ''}${d.essential ? `<span class="badge badge-warn">${icon('alert')}Essencial em risco</span>` : ''}${!E.known(d) ? '<span class="badge badge-warn">Taxa não informada</span>' : ''}${done ? '<span class="badge badge-ok">Quitada</span>' : ''}</div>
      <div class="result-tri" style="grid-template-columns:repeat(2,minmax(0,1fr))"><div><small>Saldo</small><b>${M(d.balance)}</b><span>${d.confirmedAt ? 'confirmado em ' + d.confirmedAt.split('-').reverse().join('/') : 'sem confirmação registrada'}</span></div><div><small>Parcela</small><b>${M(d.minimum)}</b><span>vence no dia ${d.day}</span></div><div><small>Juros estimados por mês</small><b>${g.rateKnown ? M(g.monthlyInterest) : '—'}</b><span>${g.rateKnown ? 'taxa de ' + pct(d.rate) + ' ao mês' : 'informe a taxa para estimar'}</span></div><div><small>Quitação prevista</small><b style="font-size:18px">${done ? 'Quitada' : ev ? (ev.month ? Mo.endLabel(ev.month, now) : 'Agora') : 'Sem previsão'}</b><span>no plano atual</span></div></div>
      ${g.rateKnown && !g.minimumCoversInterest && !done ? `<div class="callout callout-warn">${icon('alert')}<div><b>Os juros passam da parcela</b><p>Pagando só a parcela de ${money(d.minimum)}, o saldo não cai. É um bom candidato a negociação ou a um pagamento maior.</p><button class="btn btn-secondary btn-sm" type="button" data-act="goto-neg" data-id="${id}">Comparar uma proposta</button></div></div>` : ''}
      ${mine.length ? `<div><h3 style="margin-bottom:6px">Últimos registros</h3><div class="list">${mine.map(h => `<div class="list-row"><div class="grow"><div class="title-sm">${esc(h.date)}</div><div class="sub">${h.kind === 'adjustment' ? 'Ajuste de saldo' : 'Pagamento'}</div></div><div class="title-sm">${h.kind === 'adjustment' ? (h.amount > 0 ? '+ ' : '− ') + M(Math.abs(h.amount)) : M(h.amount)}</div></div>`).join('')}</div></div>` : ''}
      <div class="dlg-foot">${done ? '' : `<button class="btn btn-primary" type="button" data-act="pay" data-id="${id}">Registrar pagamento</button>`}<button class="btn btn-secondary" type="button" data-act="edit" data-id="${id}">${icon('edit')}Editar</button>${done ? '' : `<button class="btn btn-secondary" type="button" data-act="adjust" data-id="${id}">Ajustar saldo</button><button class="btn btn-secondary" type="button" data-act="confirm-balance" data-id="${id}">${icon('check')}Confirmar saldo</button>`}<button class="btn btn-danger" type="button" data-act="delete" data-id="${id}">${icon('trash')}Excluir</button></div>`);
  };

  F.adjustModal = id => {
    const a = App(), d = a.s.debts.find(x => x.id === id); if (!d) return;
    U.open('Ajustar saldo', `<p>Use quando o credor informar um saldo diferente do cadastrado, por exemplo por juros ou correção. <b>Isto não é um pagamento.</b></p><form id="adj-form" class="stack">${field('Novo saldo de ' + esc(d.name), brl('balance', d.balance.toFixed(2), 'required'), `Saldo cadastrado: ${money(d.balance)}`)}<div class="dlg-foot"><button class="btn btn-primary" type="submit">Registrar ajuste</button><button class="btn btn-secondary" type="button" data-act="close">Cancelar</button></div></form>`);
    $('#adj-form').onsubmit = e => {
      e.preventDefault(); const nb = nz(e.target.elements.balance.value);
      if (!(nb >= 0)) return U.toast('Informe um saldo válido.');
      const now = a.now(), diff = r2(nb - d.balance), pid = uid();
      a.commit(st => {
        const cur = st.debts.find(x => x.id === id); cur.balance = r2(nb); cur.confirmedAt = Mo.isoDate(now);
        if (Math.abs(diff) > 0.004) st.history.push({ paymentId: pid, debtId: id, name: cur.name, amount: diff, date: todayBR(now), iso: Mo.isoDate(now), kind: 'adjustment' });
      }, 'Saldo ajustado e confirmado. Nenhum pagamento foi registrado.', Math.abs(diff) > 0.004 ? { label: 'Desfazer', fn: () => F.undo(pid, true) } : undefined);
      U.close();
    };
  };

  /* ── mês apertado ──────────────────────────────────────── */
  F.tightModal = () => {
    const a = App(), s = a.s, d = a.d, al = E.allocateTight(s.debts, d.avail);
    if (!al.rows.length) return U.open('Este mês está apertado?', '<p>Cadastre suas dívidas e o orçamento para ver uma ordem de pagamento possível.</p>');
    const st = x => x === 'full' ? '<span class="badge badge-ok">Parcela inteira</span>' : x === 'partial' ? '<span class="badge badge-warn">Parcial</span>' : '<span class="badge badge-danger">Fica de fora</span>';
    U.open('Reorganizar um mês difícil', `<p>Meses apertados acontecem. Aqui está uma ordem possível com o que você realmente tem, sem tirar do essencial.</p>
      <div class="result-tri"><div><small>Disponível</small><b>${M(d.avail)}</b><span>depois de essencial e reserva</span></div><div><small>Parcelas do mês</small><b>${M(al.totalNeed)}</b><span>${al.rows.length} dívidas</span></div><div><small>${al.shortfall > 0 ? 'Faltam' : 'Folga'}</small><b class="${al.shortfall > 0 ? 'bad' : 'good'}">${M(al.shortfall > 0 ? al.shortfall : al.left)}</b><span>${al.shortfall > 0 ? 'para cobrir tudo' : 'para antecipar'}</span></div></div>
      ${al.shortfall > 0 ? `<div style="overflow:auto"><table class="table"><caption class="sr-only">Ordem de pagamento sugerida</caption><thead><tr><th>Ordem</th><th>Dívida</th><th class="r">Parcela</th><th class="r">Pagar</th><th></th></tr></thead><tbody>${al.rows.map((r, i) => `<tr><td>${i + 1}</td><td>${esc(r.name)}${r.essential ? ' <span class="badge badge-warn">Essencial</span>' : ''}</td><td class="r">${M(r.need)}</td><td class="r"><b>${M(r.give)}</b></td><td>${st(r.status)}</td></tr>`).join('')}</tbody></table></div>
      <div class="callout callout-soft">${icon('info')}<div><b>Como ordenamos</b><p>Primeiro o que você marcou como risco ao essencial, depois a maior taxa de juros. Multas por atraso não estão incluídas. Para o que ficar de fora, converse com o credor antes do vencimento.</p></div></div>` : `<div class="callout callout-ok">${icon('check')}<div><b>As parcelas cabem neste mês</b><p>Você tem ${money(al.left)} de folga depois de pagar todas. Evite usar o dinheiro do essencial.</p></div></div>`}
      <div class="dlg-foot">${al.shortfall > 0 ? `<button class="btn btn-primary" type="button" data-act="goto-neg">Preparar uma negociação</button>` : ''}<button class="btn btn-secondary" type="button" data-act="plan-available">Usar o disponível como plano</button><button class="btn btn-secondary" type="button" data-act="close">Fechar</button></div>`, { wide: true });
  };

  /* ── introdução em passos ──────────────────────────────── */
  const W = { step: 0, name: '', income: '', expenses: '', reserve: '', debts: [], budget: '' };
  F.wizard = (reset = true) => {
    const a = App();
    if (reset) Object.assign(W, { step: 0, name: a.s.name && a.s.name !== 'Meu espaço' ? a.s.name : '', income: '', expenses: '', reserve: '', debts: [], budget: '' });
    const bar = `<div class="wizard-steps" aria-hidden="true">${[0, 1, 2, 3].map(i => `<i class="${i <= W.step ? 'on' : ''}"></i>`).join('')}</div>`;
    const av = Math.max(0, nz(W.income) - nz(W.expenses) - nz(W.reserve)) || 0;
    let title, body;
    if (W.step === 0) {
      const has = !a.s.demo && (a.s.debts.length || a.s.income);
      title = 'Seu espaço para recomeçar';
      body = `<p>O Quita junta suas dívidas, protege o essencial e mostra um próximo passo possível. Seus dados ficam só neste aparelho.</p>${has ? `<div class="callout callout-warn">${icon('alert')}<div><b>Você já tem dados aqui</b><p>Começar do zero substitui o plano atual.</p><button class="btn btn-secondary btn-sm" type="button" data-act="export">${icon('download')}Baixar cópia antes</button></div></div>` : ''}
        <div class="stack"><button class="choice" type="button" data-w="own"><b>Usar meus números</b><span>Leva uns 3 minutos. Você informa renda, essencial e dívidas.</span></button><button class="choice" type="button" data-w="demo"><b>Explorar com exemplos</b><span>Veja como funciona com dados fictícios. Dá para limpar depois.</span></button></div>`;
    } else if (W.step === 1) {
      title = 'Primeiro, o seu mês';
      body = `<p>O essencial e a reserva ficam separados antes de qualquer pagamento de dívida.</p><form id="w-form" class="stack">${field('Como podemos chamar você?', `<input class="input" name="name" maxlength="60" value="${esc(W.name)}" autocomplete="given-name">`)}<div class="form-grid">${field('Renda mensal', brl('income', W.income, 'required placeholder="0,00"'), 'Se varia, use um valor que você consegue cumprir.')}${field('Despesas essenciais', brl('expenses', W.expenses, 'required placeholder="0,00"'), 'Moradia, comida, transporte, contas básicas.')}${field('Reserva mensal', brl('reserve', W.reserve, 'placeholder="0,00"'), 'Pode ser zero.')}</div><div class="callout callout-soft">${icon('info')}<div><b>Disponível para dívidas: <span id="w-av">${money(av)}</span></b><p>Renda menos essencial e reserva.</p></div></div><div class="dlg-foot"><button class="btn btn-primary" type="submit">Continuar</button><button class="btn btn-secondary" type="button" data-w="back">Voltar</button></div></form>`;
    } else if (W.step === 2) {
      title = 'Suas dívidas';
      body = `<p>Cadastre uma por uma. Se não souber a taxa, tudo bem: marcamos como não informada.</p>${W.debts.length ? `<div class="list">${W.debts.map((d, i) => `<div class="list-row"><div class="avatar">${U.initials(d.name)}</div><div class="grow"><div class="title-sm">${esc(d.name)}</div><div class="sub">${money(d.balance)} · parcela ${money(d.minimum)} · dia ${d.day}${d.rate === null ? ' · taxa não informada' : ''}</div></div><button class="btn btn-ghost btn-sm" type="button" data-w="rm" data-i="${i}" aria-label="Remover ${esc(d.name)}">${icon('trash')}</button></div>`).join('')}</div>` : ''}
        <form id="w-debt" class="stack card card-flat" style="padding:16px">${field('Nome', `<input class="input" name="name" maxlength="80" placeholder="Ex.: Cartão PicPay" autocomplete="off">`)}<div class="form-grid">${field('Saldo atual', brl('balance', '', 'placeholder="0,00"'))}${field('Parcela mensal', brl('minimum', '', 'placeholder="0,00"'))}${field('Taxa ao mês', `<div class="input-group suffix"><input class="input" name="rate" type="number" min="0" max="100" step="0.01" inputmode="decimal" placeholder="Não sei"><span class="affix">% a.m.</span></div>`)}${field('Dia do vencimento', `<input class="input" name="day" type="number" min="1" max="31" value="10" inputmode="numeric">`)}</div><div><button class="btn btn-secondary" type="submit">${icon('plus')}Adicionar esta dívida</button></div></form>
        <div class="dlg-foot"><button class="btn btn-primary" type="button" data-w="next">${W.debts.length ? 'Continuar' : 'Pular por agora'}</button><button class="btn btn-secondary" type="button" data-w="back">Voltar</button></div>`;
    } else {
      const mins = W.debts.reduce((x, d) => x + d.minimum, 0), def = W.budget !== '' ? W.budget : (av > 0 ? av : mins);
      title = 'Seu primeiro plano';
      body = `<p>Quanto você consegue pagar por mês? Sugerimos começar pelo que cabe sem tocar no essencial.</p><div class="result-tri"><div><small>Disponível</small><b>${money(av)}</b><span>para dívidas</span></div><div><small>Parcelas somam</small><b>${money(mins)}</b><span>${W.debts.length} dívidas</span></div><div><small>${av >= mins ? 'Folga' : 'Faltam'}</small><b class="${av >= mins ? 'good' : 'bad'}">${money(Math.abs(av - mins))}</b><span>${av >= mins ? 'depois das parcelas' : 'para cobrir parcelas'}</span></div></div>
        <form id="w-plan" class="stack">${field('Pagamento mensal do plano', brl('budget', num(def, 2).replace(/\./g, '').replace(',', '.'), 'required'), av < mins ? 'As parcelas não cabem. Você poderá reorganizar o mês ou negociar depois.' : 'Você pode mudar quando quiser.')}<div class="dlg-foot"><button class="btn btn-primary" type="submit">Ver meu plano</button><button class="btn btn-secondary" type="button" data-w="back">Voltar</button></div></form>`;
    }
    const d = U.open(title, `${bar}${body}`, { wide: false });
    const w = el => d.querySelector(el);
    d.querySelectorAll('[data-w]').forEach(b => b.onclick = () => {
      const k = b.dataset.w;
      if (k === 'demo') { a.commit(st => { st.onboarded = true; }); U.close(); U.toast('Explorando com exemplos. Você pode começar com seus números em Meu espaço.'); }
      else if (k === 'own') { W.step = 1; F.wizard(false); }
      else if (k === 'back') { W.step = Math.max(0, W.step - 1); F.wizard(false); }
      else if (k === 'next') { W.step = 3; F.wizard(false); }
      else if (k === 'rm') { W.debts.splice(+b.dataset.i, 1); F.wizard(false); }
    });
    if (W.step === 1) {
      const f = w('#w-form'), upd = () => { const v = ['income', 'expenses', 'reserve'].map(k => nz(f.elements[k].value) || 0); w('#w-av').textContent = money(Math.max(0, v[0] - v[1] - v[2])); };
      f.oninput = upd;
      f.onsubmit = e => { e.preventDefault(); const v = k => nz(f.elements[k].value); if (!(v('income') > 0) || !(v('expenses') >= 0) || (f.elements.reserve.value !== '' && !(v('reserve') >= 0))) return U.toast('Informe a renda e as despesas essenciais.'); Object.assign(W, { name: f.elements.name.value.trim(), income: v('income'), expenses: v('expenses'), reserve: v('reserve') || 0 }); W.step = 2; F.wizard(false); };
    }
    if (W.step === 2) w('#w-debt').onsubmit = e => {
      e.preventDefault(); const f = e.target, name = f.elements.name.value.trim(), balance = nz(f.elements.balance.value), minimum = nz(f.elements.minimum.value), day = parseInt(f.elements.day.value, 10), rt = f.elements.rate.value === '' ? null : nz(f.elements.rate.value);
      if (!name || !(balance > 0) || !(minimum >= 0) || !(day >= 1 && day <= 31) || (rt !== null && !(rt >= 0 && rt <= 100))) return U.toast('Informe nome, saldo, parcela e um dia entre 1 e 31.');
      W.debts.push({ name, balance: r2(balance), minimum: r2(minimum), rate: rt, day }); F.wizard(false);
    };
    if (W.step === 3) w('#w-plan').onsubmit = e => {
      e.preventDefault(); const b = nz(e.target.elements.budget.value); if (!(b >= 0)) return U.toast('Informe o valor do plano.');
      const now = a.now();
      a.replace(St.blank({ name: W.name || 'Meu espaço', theme: a.s.theme, privacy: a.s.privacy }), st => {
        st.income = r2(W.income); st.expenses = r2(W.expenses); st.reserve = r2(W.reserve); st.budget = r2(b);
        st.debts = W.debts.map((x, i) => ({ id: uid() + i, name: x.name, balance: x.balance, minimum: x.minimum, rate: x.rate, day: x.day, essential: false, confirmedAt: null }));
      });
      U.close(); a.go('home'); U.toast('Seu espaço está pronto. Este é o seu primeiro passo.');
    };
  };

  /* ── busca rápida (Ctrl/⌘ + K) ─────────────────────────── */
  F.palette = () => {
    const a = App(), s = a.s;
    const cmds = [['home', 'Ir para Hoje', 'go', 'home'], ['debts', 'Ir para Dívidas', 'go', 'debts'], ['plan', 'Ir para Plano', 'go', 'plan'], ['lab', 'Ir para Simulador', 'go', 'lab'], ['negotiate', 'Ir para Negociar', 'go', 'negotiate'], ['calendar', 'Ir para Calendário', 'go', 'calendar'], ['budget', 'Ir para Orçamento', 'go', 'budget'], ['link', 'Ir para Contas e conexões', 'go', 'accounts'], ['user', 'Ir para Meu espaço', 'go', 'settings'], ['plus', 'Nova dívida', 'act', 'new-debt'], ['check', 'Registrar pagamento', 'act', 'pay-any'], ['refresh', 'Este mês está apertado', 'act', 'tight'], [s.privacy ? 'eye' : 'eyeOff', s.privacy ? 'Mostrar valores' : 'Modo discreto', 'act', 'privacy-toggle'], ['moon', 'Alternar tema', 'act', 'theme-cycle'], ['download', 'Exportar dados', 'act', 'export'], ['print', 'Imprimir plano', 'act', 'print']];
    U.open('Ir para', `<input class="input" id="pal-q" placeholder="Digite para buscar" aria-label="Buscar ação ou tela" autocomplete="off"><div class="palette" id="pal" role="listbox"></div>`);
    const list = $('#pal'); let sel = 0, cur = cmds;
    const draw = () => { list.innerHTML = cur.map((c, i) => `<button type="button" role="option" aria-selected="${i === sel}" data-i="${i}">${icon(c[0])}${esc(c[1])}</button>`).join('') || '<p class="muted" style="padding:12px">Nada encontrado.</p>'; };
    const run = i => { const c = cur[i]; if (!c) return; U.close(); setTimeout(() => (c[2] === 'go' ? a.go(c[3]) : a.act(c[3], {})), 30); };
    draw();
    $('#pal-q').oninput = e => { const q = e.target.value.trim().toLowerCase(); cur = cmds.filter(c => c[1].toLowerCase().includes(q)); sel = 0; draw(); };
    $('#pal-q').onkeydown = e => { if (e.key === 'ArrowDown') { e.preventDefault(); sel = Math.min(cur.length - 1, sel + 1); draw(); } else if (e.key === 'ArrowUp') { e.preventDefault(); sel = Math.max(0, sel - 1); draw(); } else if (e.key === 'Enter') { e.preventDefault(); run(sel); } };
    list.onclick = e => { const b = e.target.closest('button[data-i]'); if (b) run(+b.dataset.i); };
    $('#pal-q').focus();
  };

  /* ── importação com resumo ─────────────────────────────── */
  F.importFile = async file => {
    const a = App(); if (!file) return;
    if (file.size > 2000000) return U.toast('Use uma cópia com até 2 MB.');
    let data; try { data = JSON.parse(await file.text()); } catch { return U.toast('Não foi possível ler o arquivo. Use uma cópia exportada pelo Quita.'); }
    const r = St.normalize(data); if (!r.ok) return U.toast(r.error);
    const n = r.state;
    U.confirm({ title: 'Substituir o plano atual?', text: `A cópia traz ${n.debts.length} dívida${n.debts.length === 1 ? '' : 's'}, saldo total de ${money(Mo.total(n))}, ${n.history.length} registro${n.history.length === 1 ? '' : 's'} no histórico e ${n.scenarios.length} cenário${n.scenarios.length === 1 ? '' : 's'}. Os dados atuais deste navegador serão substituídos.`, label: 'Importar cópia', backup: true, onYes: () => { a.replace(n); a.go('home'); U.toast('Cópia importada. Seu plano está aqui.'); } });
  };
})(window);
