/* Quita · telas principais: Hoje, Dívidas, Plano */
(function (root) {
  'use strict';
  const U = root.QuitaUI, Mo = root.QuitaModel, E = root.QuitaEngine;
  const { esc, M, num, pct, icon, initials } = U;
  const money = Mo.money;
  const V = root.QuitaViews = {};

  const rateText = d => (E.known(d) ? pct(d.rate) + ' ao mês' : 'não informada');
  const methodName = m => (m === 'snow' ? 'Bola de neve' : 'Avalanche');
  const greeting = (now = new Date()) => { const h = now.getHours(); return h < 5 ? 'Boa madrugada' : h < 12 ? 'Bom dia' : h < 18 ? 'Boa tarde' : 'Boa noite'; };
  const dateLong = (now = new Date()) => `${['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'][now.getDay()]}, ${now.getDate()} de ${Mo.MONTHS_FULL[now.getMonth()]}`;
  const head = (title, lead, right = '') => `<header class="page-head"><div><h1>${title}</h1>${lead ? `<p>${lead}</p>` : ''}</div>${right}</header>`;
  const sourceChip = s => (s.demo ? `<span class="badge badge-warn">${icon('info')}Dados de exemplo</span>` : `<span class="badge badge-ok">${icon('shield')}Seus dados, neste aparelho</span>`);

  function debtBadges(d, now) {
    const b = [];
    if (d.balance <= 0.005) b.push('<span class="badge badge-ok">Quitada</span>');
    if (d.essential) b.push(`<span class="badge badge-warn">${icon('alert')}Essencial em risco</span>`);
    if (d.balance > 0.005) {
      if (!E.known(d)) b.push('<span class="badge badge-warn">Taxa não informada</span>');
      const n = Mo.daysSince(d.confirmedAt, now);
      if (n === null) b.push('<span class="badge badge-quiet">Saldo sem confirmação</span>');
      else if (n > Mo.STALE_DAYS) b.push(`<span class="badge badge-warn">${icon('clock')}Saldo de ${n} dias atrás</span>`);
      else b.push(`<span class="badge badge-ok">${icon('check')}Confirmado ${n === 0 ? 'hoje' : 'há ' + n + (n === 1 ? ' dia' : ' dias')}</span>`);
    }
    return b.join('');
  }
  const avatar = d => `<div class="avatar ${d.balance <= 0.005 ? 'done' : d.essential ? 'essential' : ''}" aria-hidden="true">${d.balance <= 0.005 ? icon('check') : initials(d.name)}</div>`;

  function alertBlock(a) {
    const cls = a.level === 'danger' ? 'callout-danger' : a.level === 'warn' ? 'callout-warn' : '';
    const btn = a.action ? `<button class="btn btn-secondary btn-sm" type="button" ${a.action.go ? `data-go="${a.action.go}"` : `data-act="${a.action.act}"`} ${a.action.id ? `data-id="${a.action.id}"` : ''}>${esc(a.action.label)}</button>` : '';
    return `<div class="callout ${cls}" role="${a.level === 'danger' ? 'alert' : 'note'}">${icon(a.level === 'info' ? 'info' : 'alert')}<div><b>${esc(a.title)}</b><p>${esc(a.text)}</p>${btn}</div></div>`;
  }

  function budgetCard(s) {
    const sum = Math.max(s.income, s.expenses + s.reserve + s.budget, 1), free = Mo.margin(s);
    return `<section class="card stack" aria-labelledby="bc-h"><div class="card-head"><div><h2 id="bc-h">Seu mês tem espaço para respirar?</h2><p>O essencial e a reserva ficam protegidos antes do plano.</p></div><button class="btn btn-ghost btn-sm" type="button" data-go="budget">Ajustar</button></div>
      <div><div class="stat ${free < 0 ? 'danger' : ''}"><span class="label">${free < 0 ? 'Passa da renda em' : 'Margem do mês'}</span><span class="value">${M(Math.abs(free))}</span></div></div>
      <div class="meter" role="img" aria-label="Divisão da renda: essencial ${num(s.expenses / sum * 100, 0)}%, reserva ${num(s.reserve / sum * 100, 0)}%, plano de dívidas ${num(s.budget / sum * 100, 0)}%"><i style="width:${s.expenses / sum * 100}%;background:var(--brand-2)"></i><i style="width:${s.reserve / sum * 100}%;background:var(--chart-3)"></i><i style="width:${s.budget / sum * 100}%;background:var(--chart-2)"></i></div>
      <div class="legend"><span><i style="background:var(--brand-2)"></i>Essencial ${M(s.expenses)}</span><span><i style="background:var(--chart-3)"></i>Reserva ${M(s.reserve)}</span><span><i style="background:var(--chart-2)"></i>Dívidas ${M(s.budget)}</span></div>
      <p class="muted" style="font-size:var(--fs-sm)">Renda de ${M(s.income)}. A reserva não conta como dinheiro para pagar dívidas.</p></section>`;
  }

  function milestones(s, d) {
    const pays = s.history.filter(h => (h.kind || 'payment') === 'payment');
    const quitadas = s.debts.filter(x => x.balance <= 0.005).length;
    const progress = s.paid / Math.max(d.total + s.paid, 1) * 100;
    const items = [
      ['flag', 'Primeiro pagamento', 'Registrado por você', pays.length >= 1],
      ['check', 'Primeira dívida quitada', quitadas ? `${quitadas} quitada${quitadas > 1 ? 's' : ''}` : 'Ainda por vir', quitadas >= 1],
      ['trend', 'Um quarto do caminho', `${num(Math.min(progress, 100), 0)}% já pago`, progress >= 25],
      ['spark', 'Metade do caminho', 'Metade do saldo inicial', progress >= 50],
      ['heart', 'Zerar as dívidas', 'Espaço para o que vem depois', d.total <= 0.005 && s.debts.length > 0]
    ];
    return `<section class="card stack" aria-labelledby="ms-h"><div class="card-head"><div><h2 id="ms-h">Marcos da jornada</h2><p>Cada passo real conta. O progresso muda se você corrigir saldos ou cadastrar novas dívidas.</p></div></div><div class="milestones">${items.map(m => `<div class="milestone ${m[3] ? 'reached' : ''}">${icon(m[0])}<b>${m[1]}</b><small>${m[3] ? 'Conquistado · ' + m[2] : m[2]}</small></div>`).join('')}</div></section>`;
  }

  /* ── HOJE ──────────────────────────────────────────────── */
  V.home = (s, d, ctx) => {
    const now = ctx.now, act = E.active(s.debts), alerts = d.alerts.filter(a => !a.id.startsWith('due-'));
    const top = alerts.slice(0, 2), more = alerts.length - top.length, dueSoon = d.alerts.filter(a => a.id.startsWith('due-'));
    const r = d.sim, prio = E.order(s.debts, s.method)[0];
    const fm = r.firstMonth ? r.firstMonth.payments : [];
    const prioPay = prio ? (fm.find(p => p.id === prio.id) || { amount: prio.minimum }).amount : 0;
    const prog = s.paid / Math.max(d.total + s.paid, 1) * 100;
    const conf = d.conf;
    const confBadge = `<span class="badge">${icon(conf.level === 'alta' ? 'shield' : 'info')}${esc(conf.label)}</span>`;
    const why = prio ? (prio.essential ? 'Você marcou esta dívida como risco ao essencial. Essa marcação vem de você e vence a ordem por saldo ou por juros.' : s.method === 'snow' ? 'Na bola de neve o menor saldo vem primeiro. Quando ele acaba, a parcela liberada passa para a próxima dívida.' : 'Na avalanche a maior taxa mensal vem primeiro, para reduzir o custo dos juros. A parcela liberada passa para a próxima.') : '';

    const hero = prio ? `<section class="hero" aria-labelledby="hero-h"><div><div class="eyebrow"><i></i>Foco deste mês${s.demo ? ' · exemplo' : ''}</div><h1 id="hero-h">${esc(prio.name)}</h1><div class="amount">${M(prioPay)}</div><p>Este mês, para ${esc(prio.name)}. Vence no dia ${prio.day}. As parcelas das outras dívidas continuam em dia.</p>
        <div class="row-wrap" style="margin-top:18px"><button class="btn btn-lime" type="button" data-act="pay" data-id="${prio.id}">${icon('check')}Registrar pagamento</button><button class="btn btn-secondary" type="button" data-go="plan">Ver meu plano</button></div>
        <details><summary>Por que esta ordem?</summary><p>${why} A projeção considera as taxas informadas e não inclui multas, seguros nem novos gastos.</p></details></div>
        <div><div class="ring-wrap">${U.ring(prog)}<div class="ring-center"><small>${r.ok ? 'Previsão de quitação' : 'Previsão'}</small><b>${r.ok ? (r.months ? Mo.endLabel(r.months, now) : 'Agora') : 'Sem previsão'}</b><span>${r.ok ? (r.months ? r.months + (r.months === 1 ? ' mês' : ' meses') + ' no seu ritmo' : 'Plano concluído') : 'Ajuste o valor mensal'}</span></div></div><div class="conf">${confBadge}</div>${d.unknown ? `<p style="text-align:center;font-size:var(--fs-xs);margin-top:10px">Previsão otimista: ${d.unknown} dívida${d.unknown > 1 ? 's' : ''} sem taxa.</p>` : ''}</div></section>`
      : `<section class="hero"><div><div class="eyebrow"><i></i>${s.debts.length ? 'Tudo quitado' : 'Seu novo começo'}</div><h1>${s.debts.length ? 'Sem dívidas <em>em andamento</em>.' : 'Comece pelo seu <em>orçamento</em>.'}</h1><p>${s.debts.length ? 'Você chegou ao zero. Quando quiser, planeje a reserva e as próximas metas.' : 'Informe renda e essencial, depois cadastre as dívidas. O plano aparece sozinho.'}</p><div class="row-wrap" style="margin-top:18px"><button class="btn btn-lime" type="button" data-act="${s.income ? 'new-debt' : 'wizard'}">${s.income ? 'Cadastrar dívida' : 'Começar agora'}</button></div></div><div class="ring-wrap">${U.ring(s.debts.length ? 100 : 0)}<div class="ring-center"><small>${s.debts.length ? 'Conquista' : 'Primeiro passo'}</small><b>${s.debts.length ? 'Zerado' : 'Vamos lá'}</b></div></div></section>`;

    const rows = fm.filter(p => p.amount > 0.004 || true).map(p => { const dd = act.find(x => x.id === p.id); return dd ? { d: dd, amount: p.amount, due: Mo.nextDue(dd.day, now) } : null; }).filter(Boolean).sort((a, b) => a.due.days - b.due.days);
    const paidCount = rows.filter(x => Mo.paidThisMonth(s, x.d.id, now) >= Math.min(x.amount, x.d.balance) - 0.005 && x.amount > 0).length;
    const checklist = rows.length ? `<section class="card stack" aria-labelledby="ck-h"><div class="card-head"><div><h2 id="ck-h">O que pagar este mês</h2><p>${paidCount} de ${rows.length} registrados em ${Mo.MONTHS_FULL[now.getMonth()]}</p></div><span class="badge badge-quiet">${M(rows.reduce((a, x) => a + x.amount, 0))}</span></div><div class="progress-line" role="progressbar" aria-valuemin="0" aria-valuemax="${rows.length}" aria-valuenow="${paidCount}"><i style="width:${paidCount / rows.length * 100}%"></i></div><div class="list">${rows.map(x => { const paid = Mo.paidThisMonth(s, x.d.id, now) >= Math.min(x.amount, x.d.balance) - 0.005 && x.amount > 0; return `<div class="check-row ${paid ? 'paid' : ''}"><span class="tick">${icon('check')}</span><div class="grow"><div class="title-sm">${esc(x.d.name)}</div><div class="sub">Dia ${x.d.day} · ${x.due.days === 0 ? 'hoje' : x.due.days === 1 ? 'amanhã' : 'em ' + x.due.days + ' dias'}${x.d.id === (prio && prio.id) ? ' · foco do mês' : ''}</div></div><div class="right"><div class="title-sm">${M(x.amount)}</div></div>${paid ? '<span class="badge badge-ok">Pago</span>' : `<button class="btn btn-secondary btn-sm" type="button" data-act="pay" data-id="${x.d.id}" data-amount="${x.amount}">Registrar</button>`}</div>`; }).join('')}</div><p class="muted" style="font-size:var(--fs-xs)">Valores do primeiro mês do plano. Registrar não faz transferência bancária.</p></section>` : '';

    const stats = `<div class="grid-4"><div class="card stat"><span class="label">${icon('debts')}Saldo das dívidas</span><span class="value">${M(d.total)}</span><span class="hint">${act.length} em andamento</span></div><div class="card stat"><span class="label">${icon('check')}Já ficou para trás</span><span class="value">${M(s.paid)}</span><span class="hint">Pagamentos que você registrou</span></div><div class="card stat"><span class="label">${icon('plan')}Plano mensal</span><span class="value">${M(s.budget)}</span><span class="hint">Parcelas somam ${M(d.mins)}</span></div><div class="card stat ${d.margin < 0 ? 'danger' : ''}"><span class="label">${icon('budget')}Margem do mês</span><span class="value">${M(d.margin)}</span><span class="hint">${d.margin < 0 ? 'Plano acima da renda' : 'Depois de essencial, reserva e plano'}</span></div></div>`;

    const chartHtml = ctx.homeChart === 'mix' ? U.compChart(r.schedule) : U.lineChart([{ name: 'Saldo projetado', points: r.points, color: 'var(--chart-1)' }]);
    const chartCard = act.length ? `<section class="card stack" aria-labelledby="ch-h"><div class="card-head"><div><h2 id="ch-h">${ctx.homeChart === 'mix' ? 'Para onde vai o seu dinheiro' : 'Um caminho até o zero'}</h2><p>${ctx.homeChart === 'mix' ? 'Quanto de cada pagamento reduz a dívida e quanto vira juros.' : 'Seu saldo projetado, mês a mês, com ' + methodName(s.method).toLowerCase() + '.'}</p></div><div class="seg" role="group" aria-label="Tipo de gráfico"><button type="button" data-act="home-chart" data-v="line" aria-pressed="${ctx.homeChart !== 'mix'}">Saldo</button><button type="button" data-act="home-chart" data-v="mix" aria-pressed="${ctx.homeChart === 'mix'}">Juros</button></div></div>${r.months || r.schedule.length ? chartHtml : ''}<p class="muted" style="font-size:var(--fs-xs)">Estimativa com os valores informados. Não inclui multas, seguros nem novos gastos.</p></section>` : '';

    return `<div class="page-head" style="padding:0"><div><div class="row-wrap" style="margin-bottom:6px">${sourceChip(s)}<span class="muted" style="font-size:var(--fs-sm)">${dateLong(now)}</span></div><h1>${greeting(now)}, ${esc(s.name.split(' ')[0])}.</h1></div><button class="btn btn-secondary no-print" type="button" data-act="tight">${icon('refresh')}Este mês está apertado</button></div>
      ${top.map(alertBlock).join('')}${more > 0 ? `<button class="btn btn-ghost btn-sm" type="button" data-go="plan" style="justify-self:start">Ver mais ${more} ${more === 1 ? 'aviso' : 'avisos'}</button>` : ''}
      ${hero}${stats}
      <div class="grid-2">${checklist || '<div></div>'}${budgetCard(s)}</div>
      ${chartCard}${milestones(s, d)}`;
  };

  /* ── DÍVIDAS ───────────────────────────────────────────── */
  V.debts = (s, d, ctx) => {
    const f = ctx.debtFilter, now = ctx.now;
    const list = s.debts.filter(x => f === 'all' || (f === 'paid' ? x.balance <= 0.005 : x.balance > 0.005));
    const unk = d.unknown;
    const hist = s.history.slice().reverse().slice(0, 40);
    const card = x => {
      const done = x.balance <= 0.005, nd = Mo.nextDue(x.day, now), ev = d.sim.events.find(e => e.id === x.id);
      return `<article class="debt-card ${done ? 'done' : ''}">${avatar(x)}<div class="grow"><div class="title-sm" style="font-size:var(--fs-md)">${esc(x.name)}</div><div class="badges">${debtBadges(x, now)}</div><div class="meta"><span>Taxa<b>${rateText(x)}</b></span><span>Parcela<b>${M(x.minimum)}</b></span><span>Vence<b>dia ${x.day}${done ? '' : ' · ' + (nd.days === 0 ? 'hoje' : nd.days + 'd')}</b></span></div></div><div class="right"><div class="num" style="font-size:22px;font-weight:660">${M(x.balance)}</div><div class="sub">${done ? 'sem saldo' : ev ? 'quitação prevista em ' + (ev.month ? Mo.endLabel(ev.month, now) : 'agora') : 'sem previsão'}</div></div><div class="acts">${done ? '' : `<button class="btn btn-primary btn-sm" type="button" data-act="pay" data-id="${x.id}">Pagar</button>`}<button class="btn btn-secondary btn-sm" type="button" data-act="detail" data-id="${x.id}">Detalhes</button></div></article>`;
    };
    const histRows = hist.length ? hist.map(h => `<div class="list-row"><div class="avatar ${h.kind === 'adjustment' ? '' : 'done'}" style="width:34px;height:34px;border-radius:10px">${icon(h.kind === 'adjustment' ? 'edit' : 'check')}</div><div class="grow"><div class="title-sm">${esc(h.name)}</div><div class="sub">${esc(h.date)} · ${h.kind === 'adjustment' ? 'ajuste de saldo (não é pagamento)' : 'pagamento registrado'}</div></div><div class="right title-sm ${h.kind === 'adjustment' ? '' : 'good'}">${h.kind === 'adjustment' ? (h.amount > 0 ? '+' : '−') + ' ' + M(Math.abs(h.amount)) : M(h.amount)}</div><button class="btn btn-ghost btn-sm" type="button" data-act="undo" data-id="${h.paymentId}">Desfazer</button></div>`).join('') : `<div class="empty"><div class="mark">${icon('flag')}</div><h3>Seu primeiro pagamento aparece aqui</h3><p>Registre o que você pagar. O histórico fica neste aparelho.</p></div>`;
    return `${head('Suas dívidas', 'Tudo em um lugar, com a fonte de cada número. Corrigir um saldo é diferente de registrar um pagamento.', `<button class="btn btn-primary" type="button" data-act="new-debt">${icon('plus')}Nova dívida</button>`)}
      ${unk ? `<div class="callout callout-warn">${icon('alert')}<div><b>${unk} sem taxa de juros</b><p>Taxa não informada não é zero. Você pode calcular a taxa pela parcela ao editar a dívida.</p></div></div>` : ''}
      <div class="row-wrap spread"><div class="chips" role="group" aria-label="Filtro">${[['active', 'Em andamento'], ['paid', 'Quitadas'], ['all', 'Todas']].map(x => `<button class="chip" type="button" data-act="filter" data-v="${x[0]}" aria-pressed="${f === x[0]}">${x[1]}</button>`).join('')}</div><span class="muted" style="font-size:var(--fs-sm)">Saldo atual ${M(d.total)} · parcelas ${M(d.mins)}</span></div>
      <div class="stack">${list.length ? list.map(card).join('') : `<div class="card empty"><div class="mark">${icon('debts')}</div><h2>${f === 'paid' ? 'Sua próxima conquista aparece aqui' : 'Um lugar para organizar tudo'}</h2><p>${f === 'paid' ? 'Registre pagamentos até zerar uma dívida.' : 'Adicione suas dívidas, uma de cada vez. Sem pressa.'}</p>${f === 'paid' ? '' : `<button class="btn btn-primary" type="button" data-act="new-debt">${icon('plus')}Adicionar a primeira</button>`}</div>`}</div>
      <section class="card stack" aria-labelledby="hs-h"><div class="card-head"><div><h2 id="hs-h">Histórico</h2><p>Pagamentos e ajustes registrados por você. Não são comprovantes bancários.</p></div><b class="num">${M(s.paid)}</b></div><div class="list">${histRows}</div></section>`;
  };

  /* ── PLANO ─────────────────────────────────────────────── */
  function strategyCard(s, m, r, other) {
    const sel = s.method === m;
    return `<div class="strategy ${sel ? 'selected' : ''}"><div class="row spread"><span class="eyebrow">${m === 'snow' ? 'Ganhar ritmo' : 'Reduzir juros'}</span>${sel ? '<span class="badge">Seu plano atual</span>' : ''}</div><h3 style="font-size:var(--fs-xl);letter-spacing:-.03em">${methodName(m)}</h3><p style="font-size:var(--fs-sm)">${m === 'snow' ? 'Começa pelos menores saldos. Cada dívida encerrada libera uma parcela.' : 'Começa pelas maiores taxas. O foco é pagar menos juros.'}</p><div class="big">${r.ok ? r.months + (r.months === 1 ? ' mês' : ' meses') : 'Sem previsão'}</div><div class="sub" style="font-size:var(--fs-sm)">${r.ok ? M(r.interest) + ' em juros estimados' : 'Não quita em até ' + r.horizon + ' meses'}</div><button class="btn ${sel ? 'btn-secondary' : 'btn-primary'} btn-block" type="button" data-act="strategy" data-v="${m}" ${sel ? 'disabled' : ''}>${sel ? 'Estratégia em uso' : 'Usar esta estratégia'}</button></div>`;
  }
  V.plan = (s, d, ctx) => {
    const now = ctx.now, snow = d.snow, aval = d.aval, r = d.sim, prio = E.order(s.debts, s.method);
    if (!E.active(s.debts).length) return `${head('Meu plano', 'Compare caminhos e entenda por que cada dívida vem primeiro.')}<div class="card empty"><div class="mark">${icon('plan')}</div><h2>O plano começa com uma dívida</h2><p>Cadastre pelo menos uma dívida para comparar as estratégias.</p><button class="btn btn-primary" type="button" data-act="new-debt">${icon('plus')}Cadastrar dívida</button></div>`;
    const both = snow.ok && aval.ok, diff = Math.abs(snow.interest - aval.interest);
    const conf = d.conf;
    const hyp = d.unknown ? E.simulate(s.debts, s.budget, s.method, { unknownRate: s.unknownRate }) : null;
    const stress = d.unknown ? `<section class="card stack" aria-labelledby="st-h"><div class="card-head"><div><h2 id="st-h">E se as taxas desconhecidas forem altas?</h2><p>Hipótese sua, usada só aqui. Ela não altera os cadastros.</p></div><span class="badge badge-warn">Hipótese</span></div><label class="field">Taxa mensal para as ${d.unknown} dívida${d.unknown > 1 ? 's' : ''} sem taxa<div class="input-group suffix"><input class="input" type="number" min="0" max="100" step="0.1" value="${s.unknownRate}" data-live="hyp" inputmode="decimal"><span class="affix">% a.m.</span></div></label><div class="result-tri"><div><small>Se a taxa for 0%</small><b>${r.ok ? r.months + ' meses' : 'Sem previsão'}</b><span>${r.ok ? M(r.interest) + ' de juros' : ''}</span></div><div><small id="hyp-label">Se a taxa for ${num(s.unknownRate)}%</small><b id="hyp-months">${hyp.ok ? hyp.months + ' meses' : 'Sem previsão'}</b><span id="hyp-int">${hyp.ok ? esc(money(hyp.interest)) + ' de juros' : ''}</span></div><div><small>O que fazer</small><b style="font-size:var(--fs-md)">Descobrir a taxa</b><span>Peça o contrato ou calcule pela parcela</span></div></div><button class="btn btn-secondary" type="button" data-go="debts">Completar as taxas</button></section>` : '';
    const rowsOrder = prio.map((x, i) => { const ev = r.events.find(e => e.id === x.id); return `<div class="step ${i === 0 ? 'now' : ''}"><span class="dot">${i + 1}</span><div class="grow"><div class="title-sm">${esc(x.name)} ${x.essential ? '<span class="badge badge-warn">Essencial</span>' : ''}</div><p>${ev ? 'Quitação estimada ' + (ev.month ? 'em ' + Mo.endLabel(ev.month, now) + ' (mês ' + ev.month + ')' : 'com o valor extra') : 'Sem previsão no período calculado'} · libera ${M(x.minimum)} por mês</p></div></div>`; }).join('');
    return `${head('Meu plano', 'Dois caminhos, mesma base. Escolha com os motivos na mão.', `<button class="btn btn-secondary no-print" type="button" data-act="print">${icon('print')}Plano para levar</button>`)}
      <div class="print-only"><h2>Quita · plano de quitação</h2><p>Gerado em ${Mo.isoDate(now)}. Estimativa com os valores informados, sem multas, seguros ou novos gastos.</p></div>
      <div class="grid-2"><section class="card stack" aria-labelledby="cmp-h"><div class="card-head"><div><h2 id="cmp-h">Compare usando os mesmos números</h2><p>Mesma lista, mesmo valor mensal, mesmas taxas.</p></div></div><div class="grid-eq" style="gap:var(--s-4)">${strategyCard(s, 'snow', snow)}${strategyCard(s, 'avalanche', aval)}</div>
        <div class="verdict">${icon('spark')}<div><b>${both ? (diff < 0.01 ? 'As duas custam o mesmo nestes dados.' : `Diferença estimada de ${M(diff)} em juros.`) : 'Primeiro, encontre um valor mensal possível.'}</b><p style="font-size:var(--fs-sm);margin-top:4px">${both ? (diff < 0.01 ? 'Escolha a que mais ajuda você a manter o ritmo.' : (aval.interest < snow.interest ? 'A avalanche paga menos juros. A bola de neve dá vitórias mais cedo. As duas funcionam se você mantiver o ritmo.' : 'Nestes dados a bola de neve também é a mais barata.')) : 'Se os juros crescem mais que o pagamento, o prazo fica indefinido.'} Dívidas marcadas como essenciais vêm primeiro nas duas.</p></div></div></section>
        <section class="card stack" aria-labelledby="rt-h"><div class="card-head"><h2 id="rt-h">O ritmo do plano</h2></div><label class="field">Pagamento mensal<div class="input-group"><span class="affix">R$</span><input class="input" id="plan-budget" type="number" min="0" step="0.01" value="${s.budget}" inputmode="decimal"></div><small>Disponível após essencial e reserva: ${M(d.avail)}. Parcelas cadastradas: ${M(d.mins)}.</small></label><button class="btn btn-primary btn-block" type="button" data-act="save-plan">Atualizar plano</button>
        <div class="verdict">${icon('calendar')}<div><b>${r.ok ? (r.months ? Mo.endLabel(r.months, now) : 'Plano concluído') : 'Sem previsão'}</b><p style="font-size:var(--fs-sm);margin-top:4px">${r.ok ? 'Previsão com pagamento mensal fixo e as taxas informadas.' : 'Aumente o pagamento ou negocie as condições.'}</p></div></div><button class="btn btn-ghost" type="button" data-go="lab" style="justify-self:start">Testar antes de mudar</button></section></div>
      <div class="card stack"><div class="card-head"><div><h2>Confiança do plano</h2><p>Mede a qualidade dos dados, não a sua situação.</p></div><span class="badge ${conf.level === 'alta' ? 'badge-ok' : conf.level === 'baixa' ? 'badge-danger' : 'badge-warn'}">${esc(conf.label)}</span></div><ul style="margin:0;padding-left:20px;color:var(--ink-2);font-size:var(--fs-sm);line-height:1.8">${conf.reasons.map(x => `<li>${esc(x)}</li>`).join('')}</ul></div>
      ${stress}
      <div class="grid-2"><section class="card stack"><div class="card-head"><div><h2>O plano acontecendo</h2><p>As duas estratégias, lado a lado.</p></div></div>${U.lineChart([{ name: 'Bola de neve', points: snow.points, color: 'var(--chart-1)' }, { name: 'Avalanche', points: aval.points, color: 'var(--chart-2)', dash: true }], { noArea: false })}</section><section class="card stack"><div class="card-head"><div><h2>Ordem dos marcos</h2><p>${methodName(s.method)}${prio.some(x => x.essential) ? ' com risco ao essencial primeiro' : ''}.</p></div></div><div class="steps">${rowsOrder}</div></section></div>
      <section class="card stack"><div class="card-head"><div><h2>Para onde vai cada pagamento</h2><p>Os primeiros 24 meses do seu plano.</p></div></div>${U.compChart(r.schedule)}</section>
      <details class="disclose"><summary>Como calculamos e o que a projeção não inclui</summary><div>A cada mês aplicamos a taxa informada ao saldo. Pagamos primeiro as parcelas de todas as dívidas e levamos o restante à primeira prioridade. Cálculo interno em centavos. Não incluímos multas, seguros, impostos, variação de taxa, contagem por dias corridos nem novos gastos. A taxa cadastrada pode não ser o custo efetivo total do contrato. Dívida sem taxa entra como 0% apenas para um cenário otimista, sinalizado. Confirme saldos e condições com o credor. Versão do motor ${E.VERSION}.</div></details>`;
  };
})(window);
