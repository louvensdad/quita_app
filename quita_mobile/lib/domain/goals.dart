/// Reserva e sonhos: prazo, contribuição sugerida, reserva conforme a renda e o efeito de cada escolha nas dívidas.
/// O dinheiro fica no banco da pessoa. Valor planejado nunca aparece como guardado: guardado é só o que foi registrado.
library;

import 'dart:math' as math;

import '../core/money.dart';
import 'engine.dart';
import 'ledger.dart';
import 'model.dart';
import 'savings.dart';

/// Meses entre o mês atual e o mês do prazo (AAAA-MM). Negativo se o prazo já passou; 0 se é o mês atual.
int monthsUntil(String deadline, DateTime now) {
  final d = monthStart(deadline);
  return (d.year - now.year) * 12 + d.month - now.month;
}

/// Quanto guardar por mês para chegar ao prazo: o que falta dividido pelos meses até lá (mínimo 1), arredondado para cima em reais.
/// null sem meta ou sem prazo; 0 se a meta já foi alcançada.
int? neededMonthly(int saved, int target, String? deadline, DateTime now) {
  if (target <= 0 || deadline == null) return null;
  final rest = target - saved;
  if (rest <= 0) return 0;
  final n = math.max(1, monthsUntil(deadline, now));
  return ((rest / n) / 100).ceil() * 100;
}

enum GoalStatus { noTarget, reached, noPlan, onTrack, behind, late }

class GoalProgress {
  final int saved, target, monthly;
  final int? needed; // por mês, para chegar no prazo
  final int? months; // meses até a meta no ritmo planejado (só aportes, sem rendimento)
  final GoalStatus status;
  const GoalProgress({required this.saved, required this.target, required this.monthly, required this.needed, required this.months, required this.status});
  int get rest => math.max(0, target - saved);
  double? get ratio => target > 0 ? math.min(1.0, saved / target) : null;
}

GoalProgress progressOf(SavingsGoal g, int saved, DateTime now) {
  final needed = neededMonthly(saved, g.target, g.deadline, now);
  final months = monthsToTarget(saved, g.target, g.monthly);
  GoalStatus status;
  if (g.target <= 0) {
    status = GoalStatus.noTarget;
  } else if (saved >= g.target) {
    status = GoalStatus.reached;
  } else if (g.deadline != null && monthsUntil(g.deadline!, now) < 0) {
    status = GoalStatus.late;
  } else if (g.monthly <= 0) {
    status = GoalStatus.noPlan;
  } else if (needed != null && g.monthly < needed) {
    status = GoalStatus.behind;
  } else {
    status = GoalStatus.onTrack;
  }
  return GoalProgress(saved: saved, target: g.target, monthly: g.monthly, needed: needed, months: months, status: status);
}

/// Mês (rótulo curto) em que a meta chega no ritmo planejado. O aporte do mês atual conta como o primeiro.
String? reachLabel(GoalProgress p, DateTime now) => p.months == null || p.months == 0 ? null : endLabel(p.months!, now);

String deadlineLabel(String deadline) => monthLabel(monthStart(deadline));

/// Frase curta do estado da meta, sem esconder que planejado não é guardado.
String goalStatusText(SavingsGoal g, GoalProgress p, DateTime now, {bool hide = false}) {
  String v(int c) => hide ? '••••' : brl(c);
  final reach = reachLabel(p, now);
  return switch (p.status) {
    GoalStatus.noTarget => 'Sem valor desejado. Tudo o que você registrar fica guardado aqui.',
    GoalStatus.reached => 'Meta alcançada.',
    GoalStatus.late => 'O prazo (${deadlineLabel(g.deadline!)}) passou e faltam ${v(p.rest)}. Escolha um novo prazo.',
    GoalStatus.noPlan => p.needed != null
        ? 'Para chegar em ${deadlineLabel(g.deadline!)}, seriam ${v(p.needed!)} por mês. Ainda não há contribuição planejada.'
        : 'Ainda não há contribuição planejada.',
    GoalStatus.behind => 'Com ${v(p.monthly)} por mês, chega em $reach, depois do prazo (${deadlineLabel(g.deadline!)}). Para chegar no prazo, seriam ${v(p.needed!)} por mês.',
    GoalStatus.onTrack => g.deadline == null ? 'Com ${v(p.monthly)} por mês, chega em $reach.' : 'Com ${v(p.monthly)} por mês, chega em $reach, dentro do prazo.',
  };
}

// ───────── reserva de emergência ─────────

enum IncomeKind { fixed, variable, unknown }

/// Renda fixa ou variável, pelos registros: receitas dos últimos 3 meses fechados (variação acima de 20% = variável)
/// ou recebimentos semanais e quinzenais. Sem dados suficientes, desconhecida.
IncomeKind incomeKind(Ledger l, List<Movement> history, DateTime now) {
  final cur = monthKey(now);
  final totals = [for (var i = 1; i <= 3; i++) summarize(l, history, addMonths(cur, -i)).income].where((v) => v > 0).toList();
  if (totals.length >= 2) {
    final hi = totals.reduce(math.max), lo = totals.reduce(math.min);
    return (hi - lo) / hi > .2 ? IncomeKind.variable : IncomeKind.fixed;
  }
  final incomes = l.recurring.where((r) => r.active && r.kind == EntryKind.income && r.freq != Freq.once).toList();
  if (incomes.isEmpty) return IncomeKind.unknown;
  return incomes.any((r) => r.freq != Freq.monthly) ? IncomeKind.variable : IncomeKind.fixed;
}

class ReserveSuggestion {
  final int essentials; // por mês
  final bool fromBudget; // false = média dos gastos registrados
  final IncomeKind income;
  final int months; // sugerido
  const ReserveSuggestion({required this.essentials, required this.fromBudget, required this.income, required this.months});
  int get target => essentials * months;
  int amountFor(int m) => essentials * m;

  String get reason => switch (income) {
        IncomeKind.fixed => 'Sua renda tem sido parecida todo mês. O costume, nesse caso, é começar com 3 meses de despesas essenciais.',
        IncomeKind.variable => 'Sua renda muda de um mês para outro. Com renda variável, o costume é guardar mais: cerca de 6 meses de despesas essenciais.',
        IncomeKind.unknown => 'Ainda não há receitas registradas para saber se a renda é fixa ou variável. O costume é guardar de 3 a 6 meses de despesas essenciais.',
      };
}

/// Opções de meses oferecidas na escolha da reserva. A pessoa escolhe; o Quita só sugere.
const reserveMonthOptions = [3, 4, 6, 9];

/// Sugestão de reserva: essenciais do orçamento (ou média gasta nos últimos meses) vezes 3, 4 ou 6 meses, conforme a renda.
/// null quando não há como estimar as despesas.
ReserveSuggestion? reserveSuggestion({required Budget budget, required Ledger l, required List<Movement> history, required DateTime now}) {
  var essentials = budget.expenses;
  var fromBudget = true;
  if (essentials <= 0) {
    final cur = monthKey(now);
    final spent = [for (var i = 1; i <= 3; i++) summarize(l, history, addMonths(cur, -i)).spent].where((v) => v > 0).toList();
    if (spent.isEmpty) return null;
    essentials = spent.fold(0, (a, v) => a + v) ~/ spent.length;
    fromBudget = false;
  }
  final k = incomeKind(l, history, now);
  return ReserveSuggestion(essentials: essentials, fromBudget: fromBudget, income: k, months: switch (k) { IncomeKind.fixed => 3, IncomeKind.variable => 6, IncomeKind.unknown => 4 });
}

// ───────── metas com dívidas: guardar, quitar ou dividir ─────────

enum ChoiceKind { keep, small, split, payoff }

String choiceTitle(ChoiceKind k) => switch (k) {
      ChoiceKind.keep => 'Guardar o valor todo na meta',
      ChoiceKind.small => 'Guardar uma pequena quantia',
      ChoiceKind.split => 'Adiar parte da meta',
      ChoiceKind.payoff => 'Acelerar a quitação',
    };

/// Uma forma de dividir o mesmo valor mensal entre a meta e as dívidas.
class GoalChoice {
  final ChoiceKind kind;
  final int toGoal, toDebts; // por mês
  final int? goalMonths; // meses até a meta; null se não chega em 50 anos
  final int debtMonths; // meses até quitar tudo
  final int interest; // juros totais estimados das dívidas
  final bool debtsOk; // o plano de dívidas fecha
  const GoalChoice({required this.kind, required this.toGoal, required this.toDebts, required this.goalMonths, required this.debtMonths, required this.interest, required this.debtsOk});
}

class GoalDecision {
  final int amount; // valor mensal em jogo
  final List<GoalChoice> choices; // keep, small, split, payoff
  final ChoiceKind suggested;
  final String why;
  final int room; // quanto sobra por mês depois de essenciais, plano de dívidas e outras metas
  final bool minimumsCovered; // o plano atual paga ao menos as parcelas mínimas
  const GoalDecision({required this.amount, required this.choices, required this.suggested, required this.why, required this.room, required this.minimumsCovered});
  GoalChoice of(ChoiceKind k) => choices.firstWhere((c) => c.kind == k);
  bool get fits => amount <= room;
}

/// Meses até juntar o que falta: [g] por mês enquanto há dívidas e o valor todo ([all]) depois que elas acabam.
int? _goalMonths(int rest, int g, int all, int debtMonths) {
  if (rest <= 0) return 0;
  var bal = 0;
  for (var m = 1; m <= 600; m++) {
    bal += m <= debtMonths ? g : all;
    if (bal >= rest) return m;
  }
  return null;
}

/// Compara quatro formas de usar [amount] por mês: tudo na meta, um quarto, metade ou tudo nas dívidas.
/// O valor que não vai para a meta entra no plano de dívidas. Depois da quitação, o valor todo passa para a meta.
/// Não muda nada: só mostra o efeito. A pessoa decide.
GoalDecision? goalDecision({
  required SavingsGoal goal,
  required int saved,
  required int amount,
  required List<Debt> debts,
  required Budget budget,
  required Method method,
  required int otherGoalsMonthly,
  List<EngineDebt>? engine,
}) {
  final open = debts.where((d) => d.open).toList();
  if (open.isEmpty || amount <= 0) return null;
  final eng = engine?.where((e) => e.balance > 0).toList() ?? open.map((d) => d.toEngine()).toList();
  final rest = math.max(0, goal.target - saved);
  final small = math.max(100, (amount / 4 / 100).round() * 100).clamp(0, amount);
  final half = ((amount / 2) / 100).round() * 100;
  GoalChoice build(ChoiceKind k, int toGoal) {
    final toDebts = amount - toGoal;
    final s = simulate(eng, budget.plan + toDebts, method);
    return GoalChoice(kind: k, toGoal: toGoal, toDebts: toDebts, goalMonths: goal.target > 0 ? _goalMonths(rest, toGoal, amount, s.ok ? s.months : 600) : null, debtMonths: s.months, interest: s.interest, debtsOk: s.ok);
  }

  final choices = [build(ChoiceKind.keep, amount), build(ChoiceKind.small, small), build(ChoiceKind.split, half), build(ChoiceKind.payoff, 0)];
  final mins = open.fold(0, (a, d) => a + d.minimum);
  final room = budget.income - budget.expenses - budget.plan - otherGoalsMonthly;
  final top = open.map((d) => d.rate).whereType<double>().fold<double?>(null, (a, r) => a == null || r > a ? r : a);

  ChoiceKind suggested;
  String why;
  if (budget.plan < mins) {
    suggested = ChoiceKind.payoff;
    why = 'O plano de dívidas (${brl(budget.plan)}) não cobre as parcelas mínimas (${brl(mins)}). Antes de guardar, o mais seguro é cobrir as parcelas.';
  } else if (goal.kind == GoalKind.reserve && saved < budget.expenses) {
    suggested = ChoiceKind.small;
    why = 'Uma reserva pequena evita novas dívidas quando surge um imprevisto. Guardar um pouco e mandar o resto para as dívidas protege as duas coisas.';
  } else if (top != null && top >= 3) {
    suggested = ChoiceKind.payoff;
    why = 'Sua dívida mais cara cobra ${pct(top)} ao mês. Nenhuma aplicação comum rende isso, então quitar antes costuma sair mais barato.';
  } else if (top != null && top >= 1) {
    suggested = ChoiceKind.split;
    why = 'Sua dívida mais cara cobra ${pct(top)} ao mês. Dividir o valor reduz juros sem parar a meta.';
  } else {
    suggested = ChoiceKind.keep;
    why = top == null ? 'Sem a taxa de juros das dívidas não dá para comparar com o rendimento. Informe as taxas para uma sugestão melhor.' : 'Os juros das suas dívidas são baixos. Manter a meta no ritmo planejado faz sentido.';
  }
  return GoalDecision(amount: amount, choices: choices, suggested: suggested, why: why, room: room, minimumsCovered: budget.plan >= mins);
}

// ───────── avisos das metas ─────────

/// Metas de prioridade alta ou média fora do ritmo do prazo. Informativo: a pessoa decide se ajusta.
List<QuitaAlert> goalAlerts(List<SavingsGoal> goals, int Function(int goalId) savedOf, DateTime now) {
  final out = <QuitaAlert>[];
  for (final g in goals) {
    if (g.priority > 1) continue;
    final p = progressOf(g, savedOf(g.id), now);
    if (p.status != GoalStatus.behind && p.status != GoalStatus.late) continue;
    out.add(QuitaAlert(
      'goal-${g.id}',
      AlertLevel.info,
      p.status == GoalStatus.late ? 'O prazo de "${g.name}" passou' : '"${g.name}" não chega no prazo',
      goalStatusText(g, p, now),
      action: 'goal:${g.id}',
      actionLabel: 'Ver meta',
      group: AlertGroup.goals,
      signature: '${p.status.name}|${g.deadline}|${g.monthly}|${p.rest ~/ 10000}',
    ));
  }
  return out;
}
