/* Quita · motor financeiro determinístico (v3)
   Cálculo interno em centavos inteiros. A API recebe e devolve reais.
   Não inclui multas, seguros, impostos, CET nem regras diárias de contrato. */
(function (root) {
  'use strict';
  const VERSION = '3.0.0';
  const HORIZON = 600;
  const toC = n => Math.round((Number(n) || 0) * 100);
  const fromC = c => c / 100;
  const known = d => d.rate !== null && d.rate !== undefined && d.rate !== '' && Number.isFinite(Number(d.rate));
  const rateOf = (d, hyp = 0) => (known(d) ? Number(d.rate) : hyp);
  const active = ds => ds.filter(d => d.balance > 0.005);

  /* Ordem de prioridade: risco ao essencial vence; depois a estratégia; depois o id (desempate estável). */
  function order(ds, method, hyp = 0) {
    return [...active(ds)].sort((a, b) =>
      (Number(!!b.essential) - Number(!!a.essential)) ||
      (method === 'avalanche' ? rateOf(b, hyp) - rateOf(a, hyp) : a.balance - b.balance) ||
      a.id - b.id);
  }

  /* options:
       extra        abate imediato antes dos juros
       shock        reduz só o pagamento do primeiro mês (compatível com a v2)
       adjustments  [{from,to,amount}] soma (ou subtrai, se negativo) ao pagamento nos meses from..to (1 = primeiro mês)
       unknownRate  hipótese de taxa mensal (%) para dívidas sem taxa informada (padrão 0, apenas otimista)
     Dívidas com fixed:true (acordos) pagam só a parcela e nunca recebem excedente. */
  function simulate(debts, budget, method = 'snow', o = {}) {
    const hyp = Number.isFinite(o.unknownRate) ? Math.max(0, o.unknownRate) : 0;
    const adj = Array.isArray(o.adjustments) ? o.adjustments : [];
    const act = active(debts);
    const mk = d => ({ id: d.id, name: d.name, bal: toC(d.balance), rate: rateOf(d, hyp), min: toC(d.minimum), fixed: !!d.fixed, known: known(d) });
    let ds = [...act.filter(d => d.fixed).map(mk), ...order(act.filter(d => !d.fixed), method, hyp).map(mk)];
    const assumed = ds.filter(d => !d.known).map(d => d.id);
    const events = [], schedule = [];
    let interestC = 0, paidC = 0, months = 0, firstMonth = null;
    let extra = Math.max(0, toC(o.extra));
    const shock = Math.max(0, toC(o.shock));
    const budgetC = Math.max(0, toC(budget));
    if (extra) {
      for (const d of ds) {
        if (d.fixed) continue;
        const p = Math.min(d.bal, extra);
        d.bal -= p; extra -= p; paidC += p;
        if (d.bal <= 0) events.push({ id: d.id, name: d.name, month: 0 });
      }
      ds = ds.filter(d => d.bal > 0);
    }
    const points = [fromC(ds.reduce((s, d) => s + d.bal, 0))];
    while (ds.length && months < HORIZON) {
      months++;
      let delta = months === 1 ? -shock : 0;
      for (const a of adj) {
        const from = Math.max(1, Math.floor(a.from || 1)), to = Math.max(from, Math.floor(a.to || from));
        if (months >= from && months <= to) delta += toC(a.amount);
      }
      let pool = Math.max(0, budgetC + delta), accrued = 0, paid = 0;
      const pays = months === 1 ? new Map() : null;
      for (const d of ds) { const i = Math.round(d.bal * d.rate / 100); d.bal += i; accrued += i; }
      for (const d of ds) {
        const p = Math.min(d.bal, d.min, pool);
        d.bal -= p; pool -= p; paid += p;
        if (pays) pays.set(d.id, (pays.get(d.id) || 0) + p);
      }
      for (const d of ds) {
        if (d.fixed) continue;
        const p = Math.min(d.bal, pool);
        d.bal -= p; pool -= p; paid += p;
        if (pays) pays.set(d.id, (pays.get(d.id) || 0) + p);
      }
      if (pays) firstMonth = { pool: fromC(Math.max(0, budgetC + delta)), payments: ds.map(d => ({ id: d.id, name: d.name, amount: fromC(pays.get(d.id) || 0) })) };
      for (const d of ds.filter(d => d.bal <= 0)) events.push({ id: d.id, name: d.name, month: months });
      ds = ds.filter(d => d.bal > 0);
      const remaining = ds.reduce((s, d) => s + d.bal, 0);
      interestC += accrued; paidC += paid;
      const interestPortion = Math.min(paid, accrued);
      schedule.push({ month: months, paid: fromC(paid), interest: fromC(accrued), interestPortion: fromC(interestPortion), principalPortion: fromC(paid - interestPortion), balance: fromC(remaining) });
      points.push(fromC(remaining));
      if (remaining > 1e14) break;
    }
    return { months, interest: fromC(interestC), totalPaid: fromC(paidC), events, points, schedule, ok: !ds.length, assumed, firstMonth, engine: VERSION, horizon: HORIZON };
  }

  /* Diagnóstico por dívida: juros do mês contra a parcela cadastrada. */
  function diagnose(debts, hyp = 0) {
    return active(debts).map(d => {
      const monthlyInterest = Math.round(toC(d.balance) * rateOf(d, hyp) / 100) / 100;
      return { id: d.id, monthlyInterest, rateKnown: known(d), minimumCoversInterest: d.minimum > monthlyInterest + 0.005 };
    });
  }

  /* Taxa mensal implícita (%) de um parcelamento: pv = valor à vista menos entrada. */
  function impliedRate(pv, pmt, n) {
    if (!(pv > 0 && pmt > 0 && Number.isInteger(n) && n >= 1)) return null;
    if (pmt * n <= pv + 1e-9) return 0;
    const f = r => (r === 0 ? pmt * n - pv : pmt * (1 - Math.pow(1 + r, -n)) / r - pv);
    let lo = 0, hi = 0.01;
    while (f(hi) > 0 && hi < 10) hi *= 2;
    if (f(hi) > 0) return null;
    for (let i = 0; i < 100; i++) { const mid = (lo + hi) / 2; if (f(mid) > 0) lo = mid; else hi = mid; }
    return +(((lo + hi) / 2) * 100).toFixed(4);
  }

  /* Mês apertado: distribui o disponível entre as parcelas. Essencial primeiro, depois maior taxa. */
  function allocateTight(debts, available, hyp = 0) {
    let left = Math.max(0, toC(available));
    const list = [...active(debts)].sort((a, b) =>
      (Number(!!b.essential) - Number(!!a.essential)) || (rateOf(b, hyp) - rateOf(a, hyp)) || a.id - b.id);
    let totalNeed = 0;
    const rows = list.map(d => {
      const need = Math.min(toC(d.minimum), toC(d.balance));
      const give = Math.min(need, left);
      left -= give; totalNeed += need;
      return { id: d.id, name: d.name, essential: !!d.essential, need: fromC(need), give: fromC(give), status: give >= need ? 'full' : give > 0 ? 'partial' : 'none' };
    });
    return { rows, left: fromC(left), totalNeed: fromC(totalNeed), shortfall: fromC(Math.max(0, totalNeed - Math.max(0, toC(available)))) };
  }

  /* Compara a situação atual com um acordo (parcelado e/ou à vista) para uma dívida. */
  function compareAgreement(debts, debtId, ag, budget, method, o = {}) {
    const d = debts.find(x => x.id === debtId);
    const base = simulate(debts, budget, method, o);
    const rest = debts.filter(x => x.id !== debtId);
    const out = { base: { months: base.months, ok: base.ok, cost: base.totalPaid } };
    const n = Number(ag.installments), parcel = Number(ag.parcel) || 0, entry = Number(ag.entry) || 0;
    if (d && parcel > 0 && n >= 1) {
      const sim = simulate([...rest, { id: -1, name: 'Acordo', balance: parcel * n, rate: 0, minimum: parcel, essential: !!d.essential, fixed: true }], budget, method, o);
      out.installment = { months: sim.months, ok: sim.ok, cost: sim.totalPaid + entry, entry };
    }
    if (d && Number(ag.cash) > 0) {
      const sim = simulate(rest, budget, method, o);
      out.cash = { months: sim.months, ok: sim.ok, cost: sim.totalPaid + Number(ag.cash), entry: Number(ag.cash) };
    }
    return out;
  }

  const api = { VERSION, HORIZON, order, simulate, active, diagnose, impliedRate, allocateTight, compareAgreement, rateOf, known };
  root.QuitaEngine = api;
  if (typeof module !== 'undefined') module.exports = api;
})(typeof window === 'undefined' ? globalThis : window);
