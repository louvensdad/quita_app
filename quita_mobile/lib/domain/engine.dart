/// Quita · motor financeiro determinístico (porte em Dart do engine.js v3.0.0).
/// Cálculo em centavos inteiros. Taxas em % ao mês. Não inclui multas, seguros, impostos, CET
/// nem regras diárias de contrato. Domínio puro: não depende de Flutter nem de rede.
library;

import 'dart:math' as math;

const String engineVersion = '3.0.0';
const int horizon = 600;

/// Bola de neve e avalanche vêm do engine.js 3.0.0. A inteligente existe só no app: ordena por [EngineDebt.tier]
/// (atraso, desconto, vitória rápida, juros altos; calculado em planning.dart) e, dentro do mesmo nível, pela maior taxa.
enum Method { snow, avalanche, smart }

class EngineDebt {
  final int id;
  final String name;
  final int balance; // centavos
  final double? rate; // % ao mês; null = desconhecida
  final int minimum; // centavos
  final bool essential;
  final bool fixed; // acordo: só paga a parcela, nunca recebe excedente
  final int tier; // só na estratégia inteligente: menor vem antes
  const EngineDebt({required this.id, required this.name, required this.balance, this.rate, this.minimum = 0, this.essential = false, this.fixed = false, this.tier = 0});
  bool get rateKnown => rate != null && rate!.isFinite;
}

double rateOf(EngineDebt d, [double hyp = 0]) => d.rateKnown ? d.rate! : hyp;
List<EngineDebt> activeDebts(List<EngineDebt> ds) => ds.where((d) => d.balance > 0).toList();

/// Ordem: risco ao essencial vence; depois a estratégia; depois o id (desempate estável).
List<EngineDebt> order(List<EngineDebt> ds, Method method, [double hyp = 0]) {
  final list = [...activeDebts(ds)];
  list.sort((a, b) {
    final e = (b.essential ? 1 : 0) - (a.essential ? 1 : 0);
    if (e != 0) return e;
    if (method == Method.smart) {
      final t = a.tier.compareTo(b.tier);
      if (t != 0) return t;
      final r = rateOf(b, hyp).compareTo(rateOf(a, hyp));
      if (r != 0) return r;
      final bal = a.balance.compareTo(b.balance);
      if (bal != 0) return bal;
    } else {
      final s = method == Method.avalanche ? rateOf(b, hyp).compareTo(rateOf(a, hyp)) : a.balance.compareTo(b.balance);
      if (s != 0) return s;
    }
    return a.id.compareTo(b.id);
  });
  return list;
}

class Adjustment {
  final int from, to; // meses (1 = primeiro)
  final int amount; // centavos; negativo reduz o pagamento
  const Adjustment({required this.from, required this.to, required this.amount});
}

class PayoffEvent {
  final int id, month;
  final String name;
  const PayoffEvent(this.id, this.name, this.month);
}

class ScheduleRow {
  final int month, paid, interest, interestPortion, principalPortion, balance;
  const ScheduleRow({required this.month, required this.paid, required this.interest, required this.interestPortion, required this.principalPortion, required this.balance});
}

class FirstMonth {
  final int pool;
  final Map<int, int> payments; // id -> centavos
  const FirstMonth(this.pool, this.payments);
}

class SimResult {
  final int months, interest, totalPaid;
  final List<PayoffEvent> events;
  final List<int> points; // saldo total no início e no fim de cada mês
  final List<ScheduleRow> schedule;
  final bool ok;
  final List<int> assumed; // ids sem taxa informada
  final FirstMonth? firstMonth;
  const SimResult({required this.months, required this.interest, required this.totalPaid, required this.events, required this.points, required this.schedule, required this.ok, required this.assumed, required this.firstMonth});
}

class _D {
  final int id;
  final String name;
  int bal;
  final double rate;
  final int min;
  final bool fixed, known;
  _D(this.id, this.name, this.bal, this.rate, this.min, this.fixed, this.known);
}

/// Simula o plano mês a mês. Juros mensais sobre o saldo; paga as parcelas até o limite do saldo;
/// o excedente vai para a primeira prioridade. Nunca paga acima do saldo. Limite de 600 meses.
SimResult simulate(List<EngineDebt> debts, int budget, Method method, {int extra = 0, int shock = 0, List<Adjustment> adjustments = const [], double unknownRate = 0}) {
  final hyp = unknownRate.isFinite ? math.max(0.0, unknownRate) : 0.0;
  final act = activeDebts(debts);
  _D mk(EngineDebt d) => _D(d.id, d.name, d.balance, rateOf(d, hyp), d.minimum, d.fixed, d.rateKnown);
  var ds = [...act.where((d) => d.fixed).map(mk), ...order(act.where((d) => !d.fixed).toList(), method, hyp).map(mk)];
  final assumed = ds.where((d) => !d.known).map((d) => d.id).toList();
  final events = <PayoffEvent>[], schedule = <ScheduleRow>[];
  var interestC = 0, paidC = 0, months = 0;
  FirstMonth? firstMonth;
  var ex = math.max(0, extra);
  final sh = math.max(0, shock), budgetC = math.max(0, budget);
  if (ex > 0) {
    for (final d in ds) {
      if (d.fixed) continue;
      final p = math.min(d.bal, ex);
      d.bal -= p;
      ex -= p;
      paidC += p;
      if (d.bal <= 0) events.add(PayoffEvent(d.id, d.name, 0));
    }
    ds = ds.where((d) => d.bal > 0).toList();
  }
  final points = <int>[ds.fold(0, (s, d) => s + d.bal)];
  while (ds.isNotEmpty && months < horizon) {
    months++;
    var delta = months == 1 ? -sh : 0;
    for (final a in adjustments) {
      final from = math.max(1, a.from), to = math.max(from, a.to);
      if (months >= from && months <= to) delta += a.amount;
    }
    var pool = math.max(0, budgetC + delta), accrued = 0, paid = 0;
    final pays = months == 1 ? <int, int>{} : null;
    for (final d in ds) {
      final i = (d.bal * d.rate / 100).round();
      d.bal += i;
      accrued += i;
    }
    for (final d in ds) {
      final p = math.min(d.bal, math.min(d.min, pool));
      d.bal -= p;
      pool -= p;
      paid += p;
      if (pays != null) pays[d.id] = (pays[d.id] ?? 0) + p;
    }
    for (final d in ds) {
      if (d.fixed) continue;
      final p = math.min(d.bal, pool);
      d.bal -= p;
      pool -= p;
      paid += p;
      if (pays != null) pays[d.id] = (pays[d.id] ?? 0) + p;
    }
    if (pays != null) firstMonth = FirstMonth(math.max(0, budgetC + delta), {for (final d in ds) d.id: pays[d.id] ?? 0});
    for (final d in ds.where((d) => d.bal <= 0)) {
      events.add(PayoffEvent(d.id, d.name, months));
    }
    ds = ds.where((d) => d.bal > 0).toList();
    final remaining = ds.fold(0, (s, d) => s + d.bal);
    interestC += accrued;
    paidC += paid;
    final ip = math.min(paid, accrued);
    schedule.add(ScheduleRow(month: months, paid: paid, interest: accrued, interestPortion: ip, principalPortion: paid - ip, balance: remaining));
    points.add(remaining);
    if (remaining > 100000000000000) break; // saldo crescente sem limite
  }
  return SimResult(months: months, interest: interestC, totalPaid: paidC, events: events, points: points, schedule: schedule, ok: ds.isEmpty, assumed: assumed, firstMonth: firstMonth);
}

class Diagnosis {
  final int id, monthlyInterest;
  final bool rateKnown, minimumCoversInterest;
  const Diagnosis(this.id, this.monthlyInterest, this.rateKnown, this.minimumCoversInterest);
}

/// Juros do mês contra a parcela cadastrada.
List<Diagnosis> diagnose(List<EngineDebt> debts, [double hyp = 0]) => activeDebts(debts).map((d) {
      final mi = (d.balance * rateOf(d, hyp) / 100).round();
      return Diagnosis(d.id, mi, d.rateKnown, d.minimum > mi);
    }).toList();

/// Taxa mensal implícita (%) de um parcelamento: pv = valor à vista menos entrada (em reais ou centavos, mesma unidade).
double? impliedRate(double pv, double pmt, int n) {
  if (!(pv > 0 && pmt > 0 && n >= 1)) return null;
  if (pmt * n <= pv + 1e-9) return 0;
  double f(double r) => r == 0 ? pmt * n - pv : pmt * (1 - math.pow(1 + r, -n)) / r - pv;
  var lo = 0.0, hi = 0.01;
  while (f(hi) > 0 && hi < 10) {
    hi *= 2;
  }
  if (f(hi) > 0) return null;
  for (var i = 0; i < 100; i++) {
    final mid = (lo + hi) / 2;
    if (f(mid) > 0) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return double.parse(((lo + hi) / 2 * 100).toStringAsFixed(4));
}

class TightRow {
  final int id, need, give;
  final String name, status; // full | partial | none
  final bool essential;
  const TightRow(this.id, this.name, this.essential, this.need, this.give, this.status);
}

class TightResult {
  final List<TightRow> rows;
  final int left, totalNeed, shortfall;
  const TightResult(this.rows, this.left, this.totalNeed, this.shortfall);
}

/// Mês apertado: distribui o disponível entre as parcelas. Essencial primeiro, depois maior taxa.
TightResult allocateTight(List<EngineDebt> debts, int available, [double hyp = 0]) {
  var left = math.max(0, available);
  final list = [...activeDebts(debts)]
    ..sort((a, b) {
      final e = (b.essential ? 1 : 0) - (a.essential ? 1 : 0);
      if (e != 0) return e;
      final r = rateOf(b, hyp).compareTo(rateOf(a, hyp));
      return r != 0 ? r : a.id.compareTo(b.id);
    });
  var totalNeed = 0;
  final rows = list.map((d) {
    final need = math.min(d.minimum, d.balance), give = math.min(need, left);
    left -= give;
    totalNeed += need;
    return TightRow(d.id, d.name, d.essential, need, give, give >= need ? 'full' : give > 0 ? 'partial' : 'none');
  }).toList();
  return TightResult(rows, left, totalNeed, math.max(0, totalNeed - math.max(0, available)));
}

class AgreementOption {
  final int months, cost, entry;
  final bool ok;
  const AgreementOption(this.months, this.ok, this.cost, this.entry);
}

class AgreementComparison {
  final AgreementOption base;
  final AgreementOption? installment, cash;
  const AgreementComparison(this.base, this.installment, this.cash);
}

/// Compara a situação atual com um acordo (parcelado e/ou à vista) para uma dívida.
AgreementComparison compareAgreement(List<EngineDebt> debts, int debtId, {int entry = 0, int parcel = 0, int installments = 1, int cash = 0, required int budget, required Method method}) {
  final d = debts.where((x) => x.id == debtId).firstOrNull;
  final base = simulate(debts, budget, method);
  final rest = debts.where((x) => x.id != debtId).toList();
  AgreementOption? inst, csh;
  if (d != null && parcel > 0 && installments >= 1) {
    final sim = simulate([...rest, EngineDebt(id: -1, name: 'Acordo', balance: parcel * installments, rate: 0, minimum: parcel, essential: d.essential, fixed: true)], budget, method);
    inst = AgreementOption(sim.months, sim.ok, sim.totalPaid + entry, entry);
  }
  if (d != null && cash > 0) {
    final sim = simulate(rest, budget, method);
    csh = AgreementOption(sim.months, sim.ok, sim.totalPaid + cash, cash);
  }
  return AgreementComparison(AgreementOption(base.months, base.ok, base.totalPaid, 0), inst, csh);
}
