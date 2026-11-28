/// Planejamento integrado: estratégia inteligente, replanejamento com antes e depois, plano do próximo salário,
/// previsão de 7 dias a 12 meses e saúde financeira. Domínio puro, centavos inteiros.
/// Real = saldo informado e o que foi registrado; planejado = valores que a pessoa destinou; projetado = estimativas.
library;

import 'dart:math' as math;

import '../core/money.dart';
import 'cash.dart';
import 'decisions.dart';
import 'engine.dart';
import 'goals.dart';
import 'ledger.dart';
import 'model.dart';
import 'savings.dart';

// ───────── estratégia inteligente ─────────

class SmartReason {
  final int tier; // 1 saldo crescendo · 2 desconto · 3 vitória rápida · 4 juros altos · 5 demais · 6 sem taxa
  final String why;
  const SmartReason(this.tier, this.why);
}

const smartHighRate = 5.0; // % ao mês
const smartDiscount = 30.0; // % de desconto numa proposta à vista

/// Prioridade do valor extra na estratégia inteligente, com o motivo em linguagem simples. Considera saldo que cresce,
/// desconto registrado em Negociar, o que sobra no plano depois das parcelas (capacidade) e os juros. Atrasos entram no
/// motivo: as parcelas de todas as dívidas são pagas antes de qualquer extra. Essencial vem antes em qualquer estratégia.
Map<int, SmartReason> smartRank({required List<Debt> debts, required List<Movement> history, required List<Proposal> proposals, required Budget budget, required DateTime now}) {
  final open = debts.where((d) => d.open).toList();
  final surplus = math.max(0, budget.plan - open.fold<int>(0, (a, d) => a + d.minimum));
  final recent = isoDate(now.subtract(const Duration(days: 120)));
  final out = <int, SmartReason>{};
  for (final d in open) {
    final best = proposals
        .where((p) => p.debtId == d.id && p.cash > 0 && p.date.compareTo(recent) >= 0 && p.cash < d.balance)
        .map((p) => (1 - p.cash / d.balance) * 100)
        .fold<double>(0, math.max);
    SmartReason r;
    if (d.rate != null && d.balance * d.rate! / 100 >= d.minimum) {
      r = SmartReason(1, 'A parcela (${brl(d.minimum)}) não cobre os juros do mês (${brl((d.balance * d.rate! / 100).round())}): o saldo cresce se não receber mais.');
    } else if (best >= smartDiscount) {
      r = SmartReason(2, 'Há uma proposta à vista com ${best.round()}% de desconto em Negociar. Juntar para quitar sai bem mais barato.');
    } else if (surplus > 0 && d.balance <= surplus * 2) {
      r = SmartReason(3, 'Acaba em até 2 meses com o que sobra no plano (${brl(surplus)} por mês) e libera ${brl(d.minimum)} por mês para as outras.');
    } else if (d.rate != null && d.rate! >= smartHighRate) {
      r = SmartReason(4, 'Juros de ${pct(d.rate!)} ao mês, dos mais caros. Cada mês a menos economiza bastante.');
    } else if (d.rate != null) {
      r = SmartReason(5, 'Juros de ${pct(d.rate!)} ao mês. Depois das mais urgentes, a taxa maior vem antes.');
    } else {
      r = const SmartReason(6, 'Sem taxa informada, fica para depois. Informe a taxa para o Quita comparar melhor.');
    }
    // Atraso: a parcela do mês já é paga antes de qualquer extra, em todas as estratégias. Quitar a dívida inteira só
    // por estar atrasada custaria mais juros (visto no emulador: R$ 619 a mais com os dados de exemplo).
    if (debtStatus(d, history, now) == DebtStatus.late) {
      r = SmartReason(r.tier, 'Está atrasada: pague a parcela do mês antes de qualquer extra (multa, juros de mora e risco de negativação). ${r.why}');
    }
    out[d.id] = r;
  }
  return out;
}

String methodLabel(Method m) => switch (m) {
      Method.snow => 'Bola de neve',
      Method.avalanche => 'Avalanche',
      Method.smart => 'Inteligente',
    };

String methodHint(Method m) => switch (m) {
      Method.snow => 'Pague as menores dívidas primeiro.',
      Method.avalanche => 'Pague as maiores taxas primeiro.',
      Method.smart => 'Saldo que cresce, descontos, vitórias rápidas e juros.',
    };

/// Por que esta dívida está nesta posição, na estratégia escolhida.
String orderReason(Debt d, Method m, Map<int, SmartReason> ranks) {
  if (d.essential) return 'Marcada como essencial: deixar de pagar afeta moradia, energia, água ou trabalho. Vem antes em qualquer estratégia.';
  return switch (m) {
    Method.snow => 'Saldo de ${brl(d.balance)}. Na bola de neve, saldos menores vêm antes.',
    Method.avalanche => d.rate == null ? 'Sem taxa informada: na avalanche, vai para o fim da fila.' : 'Juros de ${pct(d.rate!)} ao mês. Na avalanche, taxas maiores vêm antes.',
    Method.smart => ranks[d.id]?.why ?? '',
  };
}

// ───────── entradas do planejamento ─────────

/// Tudo o que as contas de planejamento precisam, num só lugar (montado pelo AppState).
class PlanInputs {
  final Ledger l;
  final List<Movement> history;
  final Budget budget;
  final List<Debt> debts;
  final List<EngineDebt> engine;
  final Method method;
  final List<SavingsGoal> goals;
  final int Function(int goalId) savedOf;
  final List<SavingsMove> moves;
  final CashOutlook cash;
  final DateTime now;
  const PlanInputs({required this.l, required this.history, required this.budget, required this.debts, required this.engine, required this.method, required this.goals, required this.savedOf, required this.moves, required this.cash, required this.now});
  List<Debt> get open => debts.where((d) => d.open).toList();
  int get minimums => open.fold(0, (a, d) => a + d.minimum);
  int get goalsMonthly => goals.fold(0, (a, g) => a + g.monthly);
  SimResult simWith(int plan) => simulate(engine, plan, method);
}

/// Gasto do dia a dia por mês: soma dos limites; sem limites, a média dos até 3 meses anteriores sem recorrentes e sem dívidas.
({int amount, bool fromLimits}) monthlyEveryday(Ledger l, DateTime now) {
  if (l.limits.isNotEmpty) return (amount: l.limits.values.fold(0, (a, v) => a + v), fromLimits: true);
  final month = monthKey(now);
  var sum = 0, months = 0;
  for (var i = 1; i <= 3; i++) {
    final m = addMonths(month, -i);
    var v = 0;
    for (final e in l.entries) {
      if (e.kind != EntryKind.expense || e.recurringId != null || e.installments > 1) continue;
      for (final x in splitsInMonth(e, m)) {
        if (x.categoryId != debtCategoryId) v += x.amount;
      }
    }
    if (v > 0) {
      sum += v;
      months++;
    }
  }
  return (amount: months == 0 ? 0 : sum ~/ months, fromLimits: false);
}

/// Receitas e despesas recorrentes previstas no mês (todas as ocorrências, confirmadas ou não).
({int income, int expenses, int receipts}) recurringIn(Ledger l, String month) {
  var inc = 0, exp = 0, n = 0;
  for (final r in l.recurring.where((r) => r.active)) {
    final k = occurrencesIn(r, month).length;
    if (r.kind == EntryKind.income) {
      inc += r.amount * k;
      n += k;
    } else {
      exp += r.amount * k;
    }
  }
  return (income: inc, expenses: exp, receipts: n);
}

/// Parcelas de compras no crédito que caem no mês (registradas: confirmadas).
int installmentsIn(Ledger l, String month) =>
    l.entries.where((e) => e.active && e.kind == EntryKind.expense && e.installments > 1).fold(0, (a, e) => a + splitsInMonth(e, month).fold(0, (b, x) => b + x.amount));

// ───────── replanejamento ─────────

class ReplanLine {
  final String label, before, after;
  final bool worse, better;
  const ReplanLine(this.label, this.before, this.after, {this.worse = false, this.better = false});
}

class Replan {
  final List<ReplanLine> lines;
  final List<String> notes;
  final int? suggestedPlan; // valor mensal do plano sugerido, se fizer sentido mudar
  final String? suggestedWhy;
  const Replan(this.lines, this.notes, this.suggestedPlan, this.suggestedWhy);
  bool get changed => lines.any((x) => x.before != x.after);
}

/// Compara o planejamento antes e depois de mudar renda, despesas, reserva ou plano. Pagamentos registrados não mudam;
/// só as projeções. Sugere um novo valor do plano quando o atual deixa de caber ou quando sobra dinheiro.
Replan compareBudgets(PlanInputs p, Budget before, Budget after) {
  final debts = p.open.isNotEmpty;
  final s0 = debts ? p.simWith(before.plan) : null, s1 = debts ? p.simWith(after.plan) : null;
  String end(SimResult s) => !s.ok ? 'sem previsão' : s.months == 0 ? 'agora' : endLabel(s.months, p.now);
  final lines = <ReplanLine>[
    ReplanLine('Disponível por mês', brl(before.available), brl(after.available), worse: after.available < before.available, better: after.available > before.available),
    ReplanLine('Margem depois do plano', brl(before.margin), brl(after.margin), worse: after.margin < before.margin, better: after.margin > before.margin),
    if (debts) ...[
      ReplanLine('Dívidas quitadas em', end(s0!), end(s1!), worse: !s1.ok && s0.ok || s1.ok && s0.ok && s1.months > s0.months, better: s1.ok && (!s0.ok || s1.months < s0.months)),
      ReplanLine('Juros estimados', s0.ok ? brl(s0.interest) : '—', s1.ok ? brl(s1.interest) : '—', worse: s1.interest > s0.interest, better: s1.interest < s0.interest),
    ],
  ];
  final goals = p.goalsMonthly;
  int room(Budget b) => b.income - b.expenses - b.plan;
  if (goals > 0) {
    String fit(Budget b) => room(b) >= goals ? 'cabem' : 'faltam ${brl(goals - math.max(0, room(b)))}';
    lines.add(ReplanLine('Metas (${brl(goals)}/mês)', fit(before), fit(after), worse: room(after) < goals && room(before) >= goals, better: room(after) >= goals && room(before) < goals));
  }
  final notes = <String>[];
  int? plan;
  String? why;
  final mins = p.minimums;
  if (debts && after.available < mins) {
    notes.add('As parcelas mínimas (${brl(mins)}) passam do disponível (${brl(after.available)}). Faltam ${brl(mins - after.available)} por mês: negocie as parcelas ou reveja a reserva.');
  } else if (debts && after.margin < 0) {
    plan = after.available;
    why = 'O plano passa do disponível. Com ${brl(plan)} por mês, as dívidas terminam em ${end(p.simWith(plan))}.';
  } else if (debts && after.available > before.available && after.margin > 0) {
    plan = after.plan + math.min(after.margin, after.available - before.available);
    why = 'Sobram ${brl(plan - after.plan)} a mais por mês. Somando ao plano, as dívidas terminam em ${end(p.simWith(plan))}. Você também pode usar nas metas.';
  }
  if (goals > 0 && room(after) < goals && room(before) >= goals) {
    notes.add('As metas planejam ${brl(goals)} por mês e sobrariam ${brl(math.max(0, room(after)))}. Ajuste as contribuições em Guardar.');
  }
  return Replan(lines, notes, plan, why);
}

// ───────── plano do próximo salário ─────────

enum SalaryKind { fixed, installments, debts, variable, extra, goals, free }

class SalaryLine {
  final SalaryKind kind;
  final String label;
  final int planned, adjusted; // adjusted: depois de considerar o recebido
  const SalaryLine(this.kind, this.label, this.planned, this.adjusted);
}

class SalaryPlan {
  final String month;
  final int expected; // previsto (recorrentes de receita, ou a renda do orçamento)
  final int received; // receitas registradas no mês
  final int pending; // receitas ainda previstas no mês
  final int receipts; // quantos recebimentos no mês
  final List<SalaryLine> lines;
  final int shortfall; // o que faltaria mesmo cortando o que dá para cortar
  final bool fromBudget; // previsto vem do orçamento (sem receitas recorrentes)
  final int overPlanned; // quanto os destinos passam da renda prevista (já cortado no previsto)
  const SalaryPlan({required this.month, required this.expected, required this.received, required this.pending, required this.receipts, required this.lines, required this.shortfall, required this.fromBudget, this.overPlanned = 0});
  int get basis => received > 0 ? received + pending : expected;
  int get difference => basis - expected;
  int get perReceiptFixed => receipts > 1 ? lines.where((x) => x.kind == SalaryKind.fixed || x.kind == SalaryKind.installments || x.kind == SalaryKind.debts).fold(0, (a, x) => a + x.adjusted) ~/ receipts : 0;
}

/// Distribui a renda do mês: fixas, parcelas do cartão, parcelas das dívidas, dia a dia, pagamento extra, reserva e metas, e o que fica livre.
/// Quando o recebido (mais o que ainda falta receber) é menor que o previsto, corta nesta ordem: livre, pagamento extra,
/// metas, dia a dia. Contas fixas e parcelas nunca são cortadas: se ainda faltar, aparece em [SalaryPlan.shortfall].
SalaryPlan salaryPlan(PlanInputs p, String month) {
  final rec = recurringIn(p.l, month);
  final fromBudget = rec.income == 0;
  final expected = fromBudget ? p.budget.income : rec.income;
  final s = summarize(p.l, p.history, month);
  final pendingInc = pendingIn(p.l, month).where((o) => o.recurring.kind == EntryKind.income).fold(0, (a, o) => a + o.recurring.amount);
  final every = monthlyEveryday(p.l, p.now);
  final fixed = rec.expenses > 0 ? rec.expenses : (every.amount == 0 ? p.budget.expenses : 0);
  final inst = installmentsIn(p.l, month);
  final mins = p.minimums;
  final extra = math.max(0, p.budget.plan - mins);
  final goals = p.goalsMonthly > 0 ? p.goalsMonthly : p.budget.reserve;
  final planned = <SalaryKind, int>{
    SalaryKind.fixed: fixed,
    SalaryKind.installments: inst,
    SalaryKind.debts: mins,
    SalaryKind.variable: every.amount,
    SalaryKind.extra: extra,
    SalaryKind.goals: goals,
  };
  final spent = planned.values.fold(0, (a, v) => a + v);
  // Mesma regra para o previsto e para o recebido: o que não cabe sai do livre, do extra, das metas e do dia a dia.
  (Map<SalaryKind, int>, int) allocate(int income) {
    final m = Map.of(planned);
    var missing = spent - income;
    m[SalaryKind.free] = math.max(0, -missing);
    for (final k in [SalaryKind.extra, SalaryKind.goals, SalaryKind.variable]) {
      if (missing <= 0) break;
      final cut = math.min(missing, m[k]!);
      m[k] = m[k]! - cut;
      missing -= cut;
    }
    return (m, math.max(0, missing));
  }

  final basis = s.income > 0 ? s.income + pendingInc : expected;
  final (plannedMap, _) = allocate(expected);
  final (adjusted, short) = allocate(basis);
  planned
    ..clear()
    ..addAll(plannedMap);
  String label(SalaryKind k) => switch (k) {
        SalaryKind.fixed => rec.expenses > 0 ? 'Despesas fixas' : 'Despesas essenciais',
        SalaryKind.installments => 'Parcelas do cartão',
        SalaryKind.debts => 'Dívidas obrigatórias',
        SalaryKind.variable => every.fromLimits ? 'Despesas variáveis (limites)' : 'Despesas variáveis (média)',
        SalaryKind.extra => 'Pagamento extra das dívidas',
        SalaryKind.goals => p.goalsMonthly > 0 ? 'Reserva e metas' : 'Reserva',
        SalaryKind.free => 'Livre',
      };
  return SalaryPlan(
    month: month,
    expected: expected,
    received: s.income,
    pending: pendingInc,
    receipts: fromBudget ? 1 : rec.receipts,
    lines: [for (final k in SalaryKind.values) if (planned[k]! > 0 || adjusted[k]! != 0 || k == SalaryKind.free) SalaryLine(k, label(k), planned[k]!, adjusted[k]!)],
    shortfall: short,
    fromBudget: fromBudget,
    overPlanned: math.max(0, spent - expected),
  );
}

// ───────── previsão ─────────

/// Real: saldo informado e o que já foi registrado. Confirmado: compromisso registrado com valor certo (parcelas de
/// compras e de dívidas). Previsto: recorrentes cadastrados e o plano. Estimado: médias e limites do dia a dia.
enum Certainty { real, confirmed, planned, estimated }

String certaintyLabel(Certainty c) => switch (c) {
      Certainty.real => 'Real',
      Certainty.confirmed => 'Confirmado',
      Certainty.planned => 'Previsto',
      Certainty.estimated => 'Estimado',
    };

class ForecastItem {
  final DateTime? date;
  final String label;
  final int amount; // positivo entra, negativo sai
  final Certainty c;
  const ForecastItem(this.date, this.label, this.amount, this.c);
}

class WindowForecast {
  final int days;
  final int? start; // saldo conhecido (real); null sem contas
  final List<ForecastItem> items;
  final DateTime? firstShort; // primeiro dia em que o saldo projetado fica negativo
  final bool everydayUnknown;
  const WindowForecast(this.days, this.start, this.items, this.firstShort, this.everydayUnknown);
  int get inflow => items.where((i) => i.amount > 0).fold(0, (a, i) => a + i.amount);
  int get outflow => items.where((i) => i.amount < 0).fold(0, (a, i) => a - i.amount);
  int? get end => start == null ? null : start! + inflow - outflow;
}

/// Próximos [days] dias: receitas e contas recorrentes ainda não confirmadas (vencidas contam hoje), parcelas das
/// dívidas pelo dia de vencimento (menos o já pago no mês) e o dia a dia estimado. Compras no crédito só entram quando
/// a fatura for paga.
WindowForecast windowForecast(PlanInputs p, int days) {
  final today = dayOf(p.now), end = today.add(Duration(days: days));
  final items = <ForecastItem>[];
  final months = {monthKey(today), monthKey(end), addMonths(monthKey(today), 1)};
  for (final m in months) {
    for (final o in pendingIn(p.l, m)) {
      final when = o.date.isBefore(today) ? today : o.date;
      if (!when.isBefore(end) || (o.date.isBefore(today) && m != monthKey(today))) continue;
      final inc = o.recurring.kind == EntryKind.income;
      if (inc && o.date.isBefore(today)) continue; // receita atrasada não conta como garantida
      items.add(ForecastItem(when, o.recurring.description + (o.date.isBefore(today) ? ' (vencida)' : ''), inc ? o.recurring.amount : -o.recurring.amount, Certainty.planned));
    }
  }
  for (final d in p.open) {
    if (d.dueDay == null || d.minimum <= 0) continue;
    for (var k = 0; k < 2; k++) {
      final y = today.year, mo = today.month + k;
      final due = dueInMonth(DateTime(y, mo).year, DateTime(y, mo).month, d.dueDay!);
      final paid = k == 0 ? paidThisMonth(p.history, d.id, p.now) : 0;
      final left = math.min(d.balance, d.minimum) - paid;
      if (left <= 0) continue;
      final when = due.isBefore(today) ? today : due;
      if (when.isBefore(end)) items.add(ForecastItem(when, 'Parcela: ${d.name}${due.isBefore(today) ? ' (atrasada)' : ''}', -left, Certainty.confirmed));
    }
  }
  final every = everydayUntil(p.l, p.history, today, end);
  if (every.amount > 0) items.add(ForecastItem(null, 'Dia a dia (${every.fromLimits ? 'pelos limites' : 'pela média'})', -every.amount, Certainty.estimated));
  items.sort((a, b) => (a.date ?? end).compareTo(b.date ?? end));
  final start = p.cash.hasBalance ? p.cash.known : null;
  DateTime? short;
  if (start != null) {
    var bal = start;
    final daily = every.amount / days;
    for (var i = 0; i < days && short == null; i++) {
      final day = today.add(Duration(days: i));
      for (final it in items.where((x) => x.date != null && civilDays(x.date!, day) == 0)) {
        bal += it.amount;
      }
      bal -= daily.round();
      if (bal < 0) short = day;
    }
  }
  return WindowForecast(days, start, items, short, every.unknown);
}

class MonthForecast {
  final String month;
  final int income, fixed, installments, debtPaid, goals, everyday; // por mês
  final int debtLeft; // saldo das dívidas no fim do mês (projetado)
  final int reserve; // reserva projetada (guardado + contribuições planejadas)
  final List<String> events; // quitações e metas alcançadas
  const MonthForecast({required this.month, required this.income, required this.fixed, required this.installments, required this.debtPaid, required this.goals, required this.everyday, required this.debtLeft, required this.reserve, required this.events});
  int get balance => income - fixed - installments - debtPaid - goals - everyday;
}

/// Próximos [n] meses a partir do atual: renda prevista, fixas previstas, parcelas confirmadas, pagamentos do plano
/// (motor), contribuições das metas, dia a dia estimado, saldo das dívidas e evolução da reserva.
List<MonthForecast> monthsForecast(PlanInputs p, int n) {
  final sim = p.open.isEmpty ? null : p.simWith(p.budget.plan);
  final every = monthlyEveryday(p.l, p.now).amount;
  final cur = monthKey(p.now);
  final reserveGoal = p.goals.where((g) => g.kind == GoalKind.reserve).firstOrNull;
  final out = <MonthForecast>[];
  for (var i = 0; i < n; i++) {
    final m = addMonths(cur, i);
    final rec = recurringIn(p.l, m);
    final events = <String>[
      if (sim != null) for (final e in sim.events.where((e) => e.month == i + 1)) 'Quita ${e.name}',
      for (final g in p.goals)
        if (g.target > 0 && g.monthly > 0 && monthsToTarget(p.savedOf(g.id), g.target, g.monthly) == i + 1) 'Meta "${g.name}" alcançada',
    ];
    // Sem contribuições nas metas, a reserva mensal do orçamento vai para a reserva de emergência (mesma regra da linha "Reserva e metas").
    final perMonth = reserveGoal == null ? 0 : reserveGoal.monthly > 0 ? reserveGoal.monthly : p.goalsMonthly == 0 ? p.budget.reserve : 0;
    final cap = reserveGoal == null || reserveGoal.target <= 0 ? 1 << 53 : math.max(reserveGoal.target, p.savedOf(reserveGoal.id));
    final reserve = reserveGoal == null ? 0 : math.min(cap, p.savedOf(reserveGoal.id) + perMonth * (i + 1));
    out.add(MonthForecast(
      month: m,
      income: rec.income > 0 ? rec.income : p.budget.income,
      fixed: rec.expenses > 0 ? rec.expenses : (every == 0 ? p.budget.expenses : 0),
      installments: installmentsIn(p.l, m),
      debtPaid: sim == null || i >= sim.schedule.length ? 0 : sim.schedule[i].paid,
      goals: p.goalsMonthly > 0 ? p.goalsMonthly : p.budget.reserve,
      everyday: every,
      debtLeft: sim == null ? 0 : sim.points[math.min(i + 1, sim.points.length - 1)],
      reserve: reserve,
      events: events,
    ));
  }
  return out;
}

// ───────── saúde financeira ─────────

enum Health { good, attention, problem, unknown }

class HealthItem {
  final String title, text;
  final Health h;
  const HealthItem(this.title, this.text, this.h);
}

/// Etapas da seção 12. Elas convivem: ter dívidas não impede de começar a reserva.
enum Stage { recovery, stability, conquest }

String stageLabel(Stage s) => switch (s) {
      Stage.recovery => 'Recuperação',
      Stage.stability => 'Estabilidade',
      Stage.conquest => 'Conquista',
    };

class HealthReport {
  final List<HealthItem> items;
  final String headline, summary;
  final Stage stage;
  final String stageText;
  const HealthReport(this.items, this.headline, this.summary, this.stage, this.stageText);
  List<HealthItem> get attention => items.where((i) => i.h == Health.problem || i.h == Health.attention).toList();
}

/// Avaliação educativa. Não é pontuação de crédito nem promessa de aprovação de empréstimo.
HealthReport healthOf(PlanInputs p) {
  final b = p.budget, cur = monthKey(p.now), today = isoDate(p.now);
  final mins = p.minimums;
  final items = <HealthItem>[];

  // 1. Essenciais
  if (b.income <= 0) {
    items.add(const HealthItem('Despesas essenciais', 'Informe a renda no orçamento para o Quita avaliar.', Health.unknown));
  } else if (b.expenses + mins <= b.income) {
    items.add(HealthItem('Despesas essenciais', 'A renda cobre os essenciais e as parcelas, com ${brl(b.income - b.expenses - mins)} de folga por mês.', Health.good));
  } else {
    items.add(HealthItem('Despesas essenciais', 'Essenciais e parcelas passam da renda em ${brl(b.expenses + mins - b.income)} por mês.', Health.problem));
  }

  // 2. Comprometimento da renda
  final inst = installmentsIn(p.l, cur);
  final share = b.income > 0 ? (mins + inst) / b.income : null;
  if (share == null) {
    items.add(const HealthItem('Renda comprometida', 'Sem renda informada.', Health.unknown));
  } else {
    final pc = (share * 100).round();
    items.add(HealthItem('Renda comprometida', '$pc% da renda vai para parcelas de dívidas e do cartão.${pc > 30 ? ' Acima de 30% o mês fica apertado.' : ''}',
        share <= .3 ? Health.good : share <= .5 ? Health.attention : Health.problem));
  }

  // 3. Contas atrasadas
  final lateDebts = p.open.where((d) => debtStatus(d, p.history, p.now) == DebtStatus.late).length;
  final lateBills = pendingIn(p.l, cur).where((o) => o.recurring.kind == EntryKind.expense && isoDate(o.date).compareTo(today) < 0).length;
  final late = lateDebts + lateBills;
  items.add(late == 0
      ? const HealthItem('Contas em dia', 'Nenhuma parcela ou conta vencida sem pagamento registrado.', Health.good)
      : HealthItem('Contas em dia', '$late ${late == 1 ? 'conta vencida' : 'contas vencidas'} sem pagamento registrado. Se já pagou, confirme.', Health.problem));

  // 4. Evolução das dívidas
  final since = isoDate(p.now.subtract(const Duration(days: 60)));
  final paid = p.history.where((h) => h.kind == MoveKind.payment && !h.reversed && h.date.compareTo(since) >= 0).fold(0, (a, h) => a + h.amount);
  if (p.open.isEmpty) {
    items.add(const HealthItem('Dívidas', 'Nenhuma dívida aberta.', Health.good));
  } else if (paid > 0) {
    items.add(HealthItem('Dívidas', 'Você pagou ${brl(paid)} das dívidas nos últimos 2 meses.', Health.good));
  } else {
    items.add(const HealthItem('Dívidas', 'Nenhum pagamento registrado nos últimos 2 meses. Registre os pagamentos para acompanhar a evolução.', Health.attention));
  }

  // 5. Regularidade da reserva
  final monthsSaved = {for (final m in p.moves) if (m.amount > 0 && !m.reversed && !m.isReversal && m.date.compareTo(addMonths(cur, -2)) >= 0) m.date.substring(0, 7)}.length;
  items.add(monthsSaved >= 3
      ? const HealthItem('Reserva', 'Você guardou algum valor em cada um dos últimos 3 meses.', Health.good)
      : monthsSaved > 0
          ? HealthItem('Reserva', 'Você guardou em $monthsSaved dos últimos 3 meses. Guardar um pouco todo mês cria o hábito.', Health.attention)
          : const HealthItem('Reserva', 'Nenhum valor guardado registrado nos últimos 3 meses. Mesmo pouco ajuda.', Health.attention));

  // 6. Estabilidade da renda
  final kind = incomeKind(p.l, p.history, p.now);
  items.add(switch (kind) {
    IncomeKind.fixed => const HealthItem('Renda', 'Sua renda tem sido parecida todo mês.', Health.good),
    IncomeKind.variable => const HealthItem('Renda', 'Sua renda varia. Uma reserva maior protege os meses mais fracos.', Health.attention),
    IncomeKind.unknown => const HealthItem('Renda', 'Registre as receitas para o Quita entender sua renda.', Health.unknown),
  });

  // 7. Limites de gastos nos 2 meses fechados
  if (p.l.limits.isEmpty) {
    items.add(const HealthItem('Limites de gastos', 'Sem limites definidos. Defina limites por categoria no Orçamento.', Health.unknown));
  } else {
    var over = 0, checked = 0;
    for (var i = 1; i <= 2; i++) {
      final s = summarize(p.l, p.history, addMonths(cur, -i));
      if (s.spent == 0) continue;
      checked++;
      over += p.l.limits.entries.where((e) => (s.spentBy[e.key] ?? 0) > e.value).length;
    }
    items.add(checked == 0
        ? const HealthItem('Limites de gastos', 'Ainda não há meses fechados com gastos registrados.', Health.unknown)
        : over == 0
            ? HealthItem('Limites de gastos', 'Gastos dentro dos limites ${checked == 2 ? 'nos últimos 2 meses' : 'no último mês'}.', Health.good)
            : HealthItem('Limites de gastos', '$over ${over == 1 ? 'limite passou' : 'limites passaram'} nos últimos meses fechados.', Health.attention));
  }

  final problems = items.where((i) => i.h == Health.problem).length;
  final goods = items.where((i) => i.h == Health.good).toList();
  final improving = problems == 0 && (p.open.isEmpty || paid > 0);
  final headline = problems > 0 ? 'Sua saúde financeira precisa de atenção.' : improving ? 'Sua saúde financeira está melhorando.' : 'Sua saúde financeira está estável.';
  final good = [
    if (paid > 0) 'reduziu suas dívidas',
    if (goods.any((i) => i.title == 'Limites de gastos')) 'manteve os gastos dentro dos limites',
    if (goods.any((i) => i.title == 'Contas em dia')) 'está com as contas em dia',
  ];
  final summary = good.isEmpty
      ? 'Comece registrando pagamentos, receitas e gastos: com isso o Quita acompanha sua evolução.'
      : 'Você ${good.length == 1 ? good.first : '${good.sublist(0, good.length - 1).join(', ')} e ${good.last}'}.';

  final reserveGoal = p.goals.where((g) => g.kind == GoalKind.reserve).firstOrNull;
  final reserveSaved = reserveGoal == null ? 0 : p.savedOf(reserveGoal.id);
  final reserveOk = reserveGoal != null && reserveGoal.target > 0 && reserveSaved >= reserveGoal.target || b.expenses > 0 && reserveSaved >= b.expenses * 3;
  final Stage stage;
  if (p.open.isNotEmpty && (late > 0 || (share ?? 0) > .3 || problems > 0)) {
    stage = Stage.recovery;
  } else if (p.open.isNotEmpty || !reserveOk) {
    stage = Stage.stability;
  } else {
    stage = Stage.conquest;
  }
  final stageText = switch (stage) {
    Stage.recovery => 'Foco em proteger os essenciais, pôr as contas em dia e reduzir juros. Dá para começar uma reserva pequena ao mesmo tempo.',
    Stage.stability => 'As dívidas estão sob controle. Foco em evitar excessos, organizar o mês e construir a reserva.',
    Stage.conquest => 'Base firme. Foco nos objetivos e em planejar compras importantes sem apertar o orçamento.',
  };
  return HealthReport(items, headline, summary, stage, stageText);
}
