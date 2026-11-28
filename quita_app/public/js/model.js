/* Quita · regras de apresentação puras (sem DOM): totais, alertas, confiança, calendário e .ics */
(function (root) {
  'use strict';
  const E = root.QuitaEngine || require('./engine.js');
  const r2 = n => Math.round(n * 100) / 100;
  const pad = n => String(n).padStart(2, '0');
  const MONTHS = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
  const MONTHS_FULL = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  const fmtBRL = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
  const money = n => fmtBRL.format(Number.isFinite(+n) ? +n : 0);
  const isoDate = d => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
  const daysIn = (y, m) => new Date(y, m + 1, 0).getDate();
  const startOfDay = d => new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const today = () => new Date();

  const total = s => r2(E.active(s.debts).reduce((a, d) => a + d.balance, 0));
  const minTotal = s => r2(E.active(s.debts).reduce((a, d) => a + d.minimum, 0));
  const available = s => Math.max(0, r2(s.income - s.expenses - s.reserve));
  const margin = s => r2(s.income - s.expenses - s.reserve - s.budget);
  const unknownRates = s => E.active(s.debts).filter(d => !E.known(d));

  function monthLabel(date) { return `${MONTHS[date.getMonth()]}/${date.getFullYear()}`; }
  function endLabel(months, now = today()) { return monthLabel(new Date(now.getFullYear(), now.getMonth() + months, 1)); }

  /* Próximo vencimento (o dia 31 vira o último dia dos meses menores). */
  function nextDue(day, now = today()) {
    const t = startOfDay(now);
    let y = t.getFullYear(), m = t.getMonth();
    let date = new Date(y, m, Math.min(day, daysIn(y, m)));
    if (date < t) { m++; if (m > 11) { m = 0; y++; } date = new Date(y, m, Math.min(day, daysIn(y, m))); }
    return { date, days: Math.round((date - t) / 864e5) };
  }

  function daysSince(iso, now = today()) {
    if (!iso) return null;
    const [y, m, d] = iso.split('-').map(Number);
    return Math.round((startOfDay(now) - new Date(y, m - 1, d)) / 864e5);
  }
  const STALE_DAYS = 35;

  function paidThisMonth(s, debtId, now = today()) {
    const key = isoDate(now).slice(0, 7);
    return r2(s.history.filter(h => h.debtId === debtId && (h.kind || 'payment') === 'payment' && h.iso && h.iso.startsWith(key)).reduce((a, h) => a + h.amount, 0));
  }

  /* Alertas: o que exige atenção vem antes de qualquer mensagem positiva. */
  function alerts(s, now = today()) {
    const out = [];
    const act = E.active(s.debts), av = available(s), mins = minTotal(s);
    if (s.income > 0 && s.expenses + s.reserve > s.income)
      out.push({ id: 'essential-over', level: 'danger', title: 'Essencial e reserva passam da renda', text: `Renda de ${money(s.income)} e essencial mais reserva de ${money(s.expenses + s.reserve)}. Revise os valores antes de assumir pagamentos.`, action: { go: 'budget', label: 'Revisar orçamento' } });
    if (act.length && mins > av)
      out.push({ id: 'mins-over', level: 'danger', title: 'As parcelas não cabem no mês', text: `As parcelas somam ${money(mins)} e o disponível é ${money(av)}. Faltam ${money(mins - av)}. Veja uma ordem de pagamento possível.`, action: { act: 'tight', label: 'Reorganizar o mês' } });
    if (act.length && s.budget > av && !(mins > av))
      out.push({ id: 'budget-over', level: 'warn', title: 'O plano usa mais que o disponível', text: `O plano de ${money(s.budget)} passa ${money(s.budget - av)} do que sobra depois do essencial e da reserva.`, action: { go: 'budget', label: 'Ajustar valores' } });
    if (act.length && s.budget < mins && !(mins > av))
      out.push({ id: 'budget-below-min', level: 'warn', title: 'O plano paga menos que as parcelas', text: `Parcelas somam ${money(mins)} e o plano é de ${money(s.budget)}. A projeção não inclui multas nem atrasos.`, action: { go: 'plan', label: 'Ver o plano' } });
    const unk = unknownRates(s);
    if (unk.length)
      out.push({ id: 'unknown-rate', level: 'warn', title: unk.length === 1 ? 'Uma dívida está sem taxa de juros' : `${unk.length} dívidas estão sem taxa de juros`, text: 'Taxa não informada não é taxa zero. A previsão mostrada é apenas um cenário otimista até você informar ou calcular a taxa.', action: { go: 'debts', label: 'Completar dados' } });
    const diag = E.diagnose(s.debts);
    for (const g of diag) {
      const d = act.find(x => x.id === g.id);
      if (d && g.rateKnown && d.minimum > 0 && !g.minimumCoversInterest)
        out.push({ id: 'no-amort-' + d.id, level: 'warn', title: `Só os juros de ${d.name} já passam da parcela`, text: `Juros estimados de ${money(g.monthlyInterest)} por mês contra parcela de ${money(d.minimum)}. Sem pagar mais que a parcela, o saldo não cai.`, action: { act: 'detail', id: d.id, label: 'Ver a dívida' } });
    }
    const stale = act.filter(d => { const n = daysSince(d.confirmedAt, now); return n !== null && n > STALE_DAYS; });
    if (stale.length)
      out.push({ id: 'stale', level: 'info', title: stale.length === 1 ? 'Um saldo pode estar desatualizado' : `${stale.length} saldos podem estar desatualizados`, text: `Última confirmação há mais de ${STALE_DAYS} dias. Confira com o credor e use "Confirmar saldo".`, action: { go: 'debts', label: 'Conferir saldos' } });
    for (const d of act) {
      const nd = nextDue(d.day, now);
      if (nd.days <= 7 && paidThisMonth(s, d.id, now) < Math.min(d.minimum, d.balance) - 0.005)
        out.push({ id: 'due-' + d.id, level: 'info', title: `${d.name} vence ${nd.days === 0 ? 'hoje' : nd.days === 1 ? 'amanhã' : 'em ' + nd.days + ' dias'}`, text: `Parcela de ${money(d.minimum)} no dia ${d.day}. Registre o pagamento quando fizer.`, action: { act: 'pay', id: d.id, label: 'Registrar pagamento' } });
    }
    const rank = { danger: 0, warn: 1, info: 2 };
    return out.sort((a, b) => rank[a.level] - rank[b.level]);
  }

  /* Confiança da projeção: descreve a qualidade dos dados, não a pessoa. */
  function confidence(s, now = today()) {
    const reasons = [], act = E.active(s.debts);
    if (s.demo) return { level: 'exemplo', label: 'Dados de exemplo', reasons: ['Os números mostrados são fictícios.'] };
    if (!act.length) return { level: 'media', label: 'Sem dívidas', reasons: ['Cadastre dívidas para calcular.'] };
    let low = false, mid = false;
    const unk = unknownRates(s);
    if (unk.length) { low = true; reasons.push(`${unk.length} sem taxa informada`); }
    if (s.budget < minTotal(s)) { low = true; reasons.push('O plano não cobre todas as parcelas'); }
    const never = act.filter(d => !d.confirmedAt).length;
    const stale = act.filter(d => { const n = daysSince(d.confirmedAt, now); return n !== null && n > STALE_DAYS; }).length;
    if (never) { mid = true; reasons.push(`${never} saldo${never > 1 ? 's' : ''} sem confirmação registrada`); }
    if (stale) { mid = true; reasons.push(`${stale} saldo${stale > 1 ? 's' : ''} com mais de ${STALE_DAYS} dias`); }
    if (!reasons.length) reasons.push('Taxas informadas e saldos confirmados recentemente.');
    return low ? { level: 'baixa', label: 'Confiança baixa', reasons } : mid ? { level: 'media', label: 'Confiança média', reasons } : { level: 'alta', label: 'Confiança alta', reasons };
  }

  /* Calendário de caixa: apenas vencimentos e dia de recebimento. Não mistura saldo de conta com renda. */
  function calendar(s, y, m) {
    const dim = daysIn(y, m), days = {};
    const put = (day, item) => { (days[day] = days[day] || []).push(item); };
    for (const d of E.active(s.debts)) put(Math.min(d.day, dim), { type: 'due', debtId: d.id, name: d.name, amount: d.minimum, essential: !!d.essential });
    if (s.incomeDay) put(Math.min(s.incomeDay, dim), { type: 'income', name: 'Recebimento de referência', amount: s.income });
    const weeks = [0, 0, 0, 0, 0];
    for (const [day, items] of Object.entries(days)) for (const it of items) if (it.type === 'due') weeks[Math.min(4, Math.floor((day - 1) / 7))] += it.amount;
    const heaviest = weeks.reduce((best, v, i) => (v > weeks[best] ? i : best), 0);
    return { y, m, dim, days, weeks: weeks.map(r2), heaviest, firstWeekday: new Date(y, m, 1).getDay() };
  }

  /* Arquivo .ics com 12 vencimentos por dívida. Valores só entram se a pessoa escolher. */
  const icsEsc = t => String(t).replace(/\\/g, '\\\\').replace(/;/g, '\\;').replace(/,/g, '\\,').replace(/\r?\n/g, '\\n');
  function fold(line) {
    const bytes = new TextEncoder(); if (bytes.encode(line).length <= 75) return line;
    const out = []; let cur = '', len = 0;
    for (const ch of line) { const b = bytes.encode(ch).length; if (len + b > (out.length ? 74 : 75)) { out.push(cur); cur = ch; len = b; } else { cur += ch; len += b; } }
    out.push(cur); return out.join('\r\n ');
  }
  function ics(s, now = today(), opts = {}) {
    const stamp = now.getUTCFullYear() + pad(now.getUTCMonth() + 1) + pad(now.getUTCDate()) + 'T' + pad(now.getUTCHours()) + pad(now.getUTCMinutes()) + pad(now.getUTCSeconds()) + 'Z';
    const lines = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Quita//Vencimentos//PT-BR', 'CALSCALE:GREGORIAN', 'X-WR-CALNAME:Quita · vencimentos'];
    for (const d of E.active(s.debts)) {
      for (let i = 0; i < 12; i++) {
        const base = new Date(now.getFullYear(), now.getMonth() + i, 1);
        const y = base.getFullYear(), m = base.getMonth(), day = Math.min(d.day, daysIn(y, m));
        const date = new Date(y, m, day);
        if (startOfDay(date) < startOfDay(now)) continue;
        const next = new Date(y, m, day + 1), ymd = x => `${x.getFullYear()}${pad(x.getMonth() + 1)}${pad(x.getDate())}`;
        lines.push('BEGIN:VEVENT', `UID:quita-${d.id}-${y}${pad(m + 1)}@quita.local`, `DTSTAMP:${stamp}`, `DTSTART;VALUE=DATE:${ymd(date)}`, `DTEND;VALUE=DATE:${ymd(next)}`,
          fold('SUMMARY:' + icsEsc('Quita: vence ' + d.name)),
          fold('DESCRIPTION:' + icsEsc(opts.values ? `Parcela planejada de ${money(d.minimum)}. Confirme valores com o credor.` : 'Lembrete criado pelo Quita. Confirme valores com o credor.')),
          'BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:Vencimento amanhã', 'TRIGGER:-P1D', 'END:VALARM', 'END:VEVENT');
      }
    }
    lines.push('END:VCALENDAR');
    return lines.join('\r\n') + '\r\n';
  }

  const api = { r2, money, isoDate, daysIn, MONTHS, MONTHS_FULL, total, minTotal, available, margin, unknownRates, monthLabel, endLabel, nextDue, daysSince, STALE_DAYS, paidThisMonth, alerts, confidence, calendar, ics };
  root.QuitaModel = api;
  if (typeof module !== 'undefined') module.exports = api;
})(typeof window === 'undefined' ? globalThis : window);
