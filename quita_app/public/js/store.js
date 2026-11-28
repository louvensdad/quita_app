/* Quita · estado, validação, migração e persistência local (chave quita-v3).
   Lê quita-v2 e quita-v1 sem apagá-los. Importação nunca confia no formato do arquivo. */
(function (root) {
  'use strict';
  const KEY = 'quita-v3', OLD = ['quita-v2', 'quita-v1'];
  const isNum = (n, min = 0, max = 1e10) => typeof n === 'number' && Number.isFinite(n) && n >= min && n <= max;
  const isoRe = /^\d{4}-\d{2}-\d{2}$/;
  const clean = (t, max) => String(t == null ? '' : t).replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, max);
  const r2 = n => Math.round(n * 100) / 100;

  function defaults() {
    return {
      version: 3, name: 'Louvensdad', demo: true, onboarded: false, theme: 'auto', privacy: false,
      income: 4200, incomeDay: 5, expenses: 2300, reserve: 250, budget: 1450, method: 'snow', unknownRate: 5,
      debts: [
        { id: 1, name: 'Cartão Nubank', balance: 1240, rate: 12.5, minimum: 180, day: 22, essential: false, confirmedAt: null },
        { id: 2, name: 'PicPay', balance: 2380, rate: 7.9, minimum: 220, day: 25, essential: false, confirmedAt: null },
        { id: 3, name: 'Financiamento Caixa', balance: 6700, rate: 1.8, minimum: 350, day: 10, essential: false, confirmedAt: null },
        { id: 4, name: 'Cartão de crédito', balance: 1860, rate: 9.5, minimum: 200, day: 28, essential: false, confirmedAt: null }
      ],
      paid: 0, history: [], scenarios: []
    };
  }
  function blank(keep = {}) {
    return { ...defaults(), ...keep, demo: false, onboarded: true, income: 0, incomeDay: null, expenses: 0, reserve: 0, budget: 0, debts: [], paid: 0, history: [], scenarios: [] };
  }

  const brToIso = s => { const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(String(s)); return m ? `${m[3]}-${m[2]}-${m[1]}` : null; };

  /* Valida e devolve um estado v3 novo, copiando só campos conhecidos. */
  function normalize(raw) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { ok: false, error: 'O arquivo não parece uma cópia do Quita.' };
    if (![undefined, 1, 2, 3].includes(raw.version)) return { ok: false, error: 'Esta cópia vem de uma versão que o app não conhece.' };
    if (!Array.isArray(raw.debts) || raw.debts.length > 500) return { ok: false, error: 'A lista de dívidas está inválida.' };
    if (!Array.isArray(raw.history) || raw.history.length > 10000) return { ok: false, error: 'O histórico está inválido.' };
    const base = defaults(), s = { ...base };
    for (const k of ['income', 'expenses', 'reserve', 'budget', 'paid']) { if (!isNum(raw[k])) return { ok: false, error: `O campo "${k}" está inválido.` }; s[k] = r2(raw[k]); }
    if (!['snow', 'avalanche'].includes(raw.method)) return { ok: false, error: 'A estratégia salva está inválida.' };
    s.method = raw.method;
    s.name = clean(raw.name, 60) || 'Meu espaço';
    s.demo = !!raw.demo;
    s.onboarded = raw.version === 3 ? !!raw.onboarded : true;
    s.theme = ['auto', 'light', 'dark'].includes(raw.theme) ? raw.theme : 'auto';
    s.privacy = !!raw.privacy;
    s.incomeDay = Number.isInteger(raw.incomeDay) && raw.incomeDay >= 1 && raw.incomeDay <= 31 ? raw.incomeDay : null;
    s.unknownRate = isNum(raw.unknownRate, 0, 100) ? raw.unknownRate : 5;
    const ids = new Set(); s.debts = [];
    for (const d of raw.debts) {
      if (!d || typeof d !== 'object') return { ok: false, error: 'Uma dívida está em formato inválido.' };
      const name = clean(d.name, 80);
      const rate = d.rate === null || d.rate === undefined ? null : d.rate;
      if (!name || !Number.isFinite(d.id) || ids.has(d.id)) return { ok: false, error: 'Há dívida sem nome ou com identificador repetido.' };
      if (!isNum(d.balance) || !isNum(d.minimum) || !(rate === null || isNum(rate, 0, 100)) || !Number.isInteger(d.day) || d.day < 1 || d.day > 31) return { ok: false, error: `Os valores de "${name}" estão fora do permitido.` };
      ids.add(d.id);
      s.debts.push({ id: d.id, name, balance: r2(d.balance), rate, minimum: r2(d.minimum), day: d.day, essential: !!d.essential, confirmedAt: typeof d.confirmedAt === 'string' && isoRe.test(d.confirmedAt) ? d.confirmedAt : null });
    }
    s.history = [];
    for (const h of raw.history) {
      if (!h || typeof h !== 'object' || typeof h.name !== 'string' || typeof h.date !== 'string' || !Number.isFinite(h.amount)) return { ok: false, error: 'Um registro do histórico está inválido.' };
      const kind = h.kind === 'adjustment' ? 'adjustment' : 'payment';
      if (kind === 'payment' && !(h.amount > 0 && h.amount <= 1e10)) return { ok: false, error: 'Um pagamento do histórico está inválido.' };
      if (kind === 'adjustment' && (h.amount === 0 || Math.abs(h.amount) > 1e10)) return { ok: false, error: 'Um ajuste do histórico está inválido.' };
      s.history.push({ paymentId: Number.isFinite(h.paymentId) ? h.paymentId : Date.now() + s.history.length, debtId: Number.isFinite(h.debtId) ? h.debtId : null, name: clean(h.name, 80), amount: r2(h.amount), date: clean(h.date, 10), iso: typeof h.iso === 'string' && isoRe.test(h.iso) ? h.iso : brToIso(h.date), kind });
    }
    s.scenarios = [];
    if (Array.isArray(raw.scenarios)) for (const sc of raw.scenarios.slice(0, 20)) {
      if (!sc || typeof sc.name !== 'string' || !isNum(sc.monthly) || !['snow', 'avalanche'].includes(sc.method)) continue;
      const events = Array.isArray(sc.events) ? sc.events.slice(0, 8).filter(e => e && isNum(Math.abs(e.amount), 0, 1e8) && Number.isInteger(e.from) && e.from >= 1 && e.from <= 600 && Number.isInteger(e.to) && e.to >= e.from && e.to <= 600).map(e => ({ label: clean(e.label, 40), amount: e.amount, from: e.from, to: e.to })) : [];
      s.scenarios.push({ id: Number.isFinite(sc.id) ? sc.id : Date.now() + s.scenarios.length, name: clean(sc.name, 50) || 'Cenário', monthly: sc.monthly, method: sc.method, extra: isNum(sc.extra) ? sc.extra : 0, events });
    }
    return { ok: true, state: s };
  }

  function load(storage) {
    const st = storage || (typeof localStorage !== 'undefined' ? localStorage : null);
    if (!st) return { state: defaults(), migrated: false };
    for (const key of [KEY, ...OLD]) {
      try {
        const raw = st.getItem(key); if (!raw) continue;
        const r = normalize(JSON.parse(raw));
        if (r.ok) return { state: r.state, migrated: key !== KEY, from: key };
      } catch { /* tenta a próxima chave */ }
    }
    return { state: defaults(), migrated: false };
  }
  function save(state, storage) {
    const st = storage || localStorage;
    try { st.setItem(KEY, JSON.stringify(state)); return true; } catch { return false; }
  }
  function eraseAll(storage) {
    const st = storage || localStorage;
    try { [KEY, ...OLD].forEach(k => st.removeItem(k)); return true; } catch { return false; }
  }
  const toJSON = s => JSON.stringify(s, null, 2);

  const api = { KEY, defaults, blank, normalize, load, save, eraseAll, toJSON };
  root.QuitaStore = api;
  if (typeof module !== 'undefined') module.exports = api;
})(typeof window === 'undefined' ? globalThis : window);
