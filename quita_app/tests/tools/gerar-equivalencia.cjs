// Gera casos aleatórios (semente fixa) com o motor de referência para o teste de equivalência Java.
// Uso: node tests/tools/gerar-equivalencia.cjs > backend/src/test/resources/engine-equivalence.json
const E = require('../../public/js/engine.js');
let seed = 20261118; const rnd = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
const int = (a, b) => a + Math.floor(rnd() * (b - a + 1));
const cases = [];
for (let c = 0; c < 300; c++) {
  const n = int(0, 6), debts = [];
  for (let i = 1; i <= n; i++) {
    const r = rnd();
    debts.push({ id: i, name: 'D' + i, balanceCents: int(0, 2_000_000), rate: r < 0.2 ? null : int(0, 1500) / 100,
      minimumCents: int(0, 80_000), essential: rnd() < 0.2, fixed: rnd() < 0.1 });
  }
  const req = { debts, budgetCents: int(0, 400_000), method: rnd() < 0.5 ? 'snow' : 'avalanche',
    unknownRate: rnd() < 0.3 ? int(0, 800) / 100 : null, extraCents: rnd() < 0.3 ? int(0, 500_000) : 0,
    shockCents: rnd() < 0.3 ? int(0, 200_000) : 0,
    adjustments: rnd() < 0.3 ? [{ from: int(1, 6), to: int(1, 12), amountCents: int(-100_000, 100_000) }] : [] };
  const r = E.simulate(debts.map(d => ({ ...d, balance: d.balanceCents / 100, minimum: d.minimumCents / 100 })), req.budgetCents / 100, req.method,
    { unknownRate: req.unknownRate ?? undefined, extra: req.extraCents / 100, shock: req.shockCents / 100,
      adjustments: req.adjustments.map(a => ({ from: a.from, to: a.to, amount: a.amountCents / 100 })) });
  const c2 = Math.round;
  cases.push({ request: req, expected: { months: r.months, interestCents: c2(r.interest * 100), totalPaidCents: c2(r.totalPaid * 100), ok: r.ok,
    assumed: r.assumed, events: r.events.map(e => [e.id, e.month]),
    firstMonth: r.firstMonth && r.firstMonth.payments.map(p => [p.id, c2(p.amount * 100)]) } });
}
process.stdout.write(JSON.stringify(cases));
