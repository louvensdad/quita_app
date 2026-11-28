/// "Quanto posso gastar?": saldo conhecido, o que já está comprometido até o próximo recebimento e o disponível estimado.
/// Domínio puro, centavos inteiros.
///
/// Três tipos de dinheiro, nunca misturados:
/// - real: saldos informados pela pessoa;
/// - estimado: saldo informado ajustado pelos lançamentos registrados depois dele;
/// - projetado: contas, parcelas, reserva e gastos do dia a dia previstos até o próximo recebimento.
/// Renda prevista nunca entra como dinheiro: ela só marca até quando o dinheiro de hoje precisa durar.
library;

import 'dart:math' as math;

import 'ledger.dart';
import 'model.dart';

enum AccountKind { checking, savings, cash, other }

String accountKindLabel(AccountKind k) => switch (k) {
      AccountKind.checking => 'Conta corrente',
      AccountKind.savings => 'Poupança ou investimento',
      AccountKind.cash => 'Dinheiro em espécie',
      AccountKind.other => 'Outra',
    };

/// Conta onde a pessoa guarda dinheiro (fora do Quita). O saldo é o que ela informou, com data e hora.
class CashAccount {
  final int id;
  String name;
  AccountKind kind;
  int balance;
  String updatedAt; // ISO com hora: lançamentos registrados depois disso ajustam a estimativa
  bool counts; // entra no disponível (a conta da reserva, por exemplo, pode ficar de fora)
  CashAccount({required this.id, required this.name, required this.kind, required this.balance, required this.updatedAt, this.counts = true});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'kind': kind.name, 'balance': balance, 'updatedAt': updatedAt, 'counts': counts};
  static CashAccount fromJson(Map<String, dynamic> j) => CashAccount(
        id: j['id'] as int, name: j['name'] as String, kind: AccountKind.values.byName(j['kind'] as String? ?? 'checking'), balance: j['balance'] as int,
        updatedAt: j['updatedAt'] as String, counts: j['counts'] as bool? ?? true,
      );
}

/// Quanto os lançamentos registrados depois de [since] mudaram o dinheiro nas contas.
/// Só conta o que aconteceu (pela data do fato) no dia do saldo informado ou depois: um pagamento de dias antes,
/// registrado só agora, já está no saldo informado e não pode ser descontado de novo.
/// Débito, Pix, dinheiro, boleto e fatura saem; receita entra; compra no crédito só pesa quando a fatura é paga;
/// transferência entre contas próprias não muda o total. Pagamentos registrados em Dívidas também saem.
int movementSince(Ledger l, List<Movement> debtHistory, String since) {
  var delta = 0;
  final day = since.substring(0, 10);
  for (final e in l.entries) {
    if (!e.active || e.createdAt.compareTo(since) <= 0 || e.date.compareTo(day) < 0) continue;
    switch (e.kind) {
      case EntryKind.income:
        delta += e.amount;
      case EntryKind.expense when e.method != PayMethod.credit:
        delta -= e.amount;
      case EntryKind.cardPayment:
        delta -= e.amount;
      default:
        break;
    }
  }
  for (final h in debtHistory) {
    if (h.kind == MoveKind.payment && !h.reversed && h.createdAt.compareTo(since) > 0 && h.date.compareTo(day) >= 0) delta -= h.amount;
  }
  return delta;
}

enum CommitKind { bill, debt, reserve, everyday }

class Commitment {
  final String label;
  final int amount;
  final DateTime? date;
  final CommitKind kind;
  final bool overdue; // a data já passou e não há confirmação
  const Commitment(this.label, this.amount, this.kind, {this.date, this.overdue = false});
}

class NextIncome {
  final DateTime date;
  final int amount;
  final String label;
  const NextIncome(this.date, this.amount, this.label);
}

class CashOutlook {
  final int known; // saldo conhecido (com o ajuste pelos lançamentos depois de informado)
  final int informed; // soma dos saldos como informados
  final String? oldestUpdate; // data do saldo mais antigo, para dizer "informado em"
  final int accounts, excluded; // contas que entram e saldo das que ficam fora
  final NextIncome? next;
  final DateTime until; // fim da janela (exclusivo)
  final List<Commitment> commitments;
  final bool everydayFromLimits, everydayUnknown;
  final DateTime today;
  const CashOutlook({required this.known, required this.informed, required this.oldestUpdate, required this.accounts, required this.excluded, required this.next, required this.until, required this.commitments, required this.everydayFromLimits, required this.everydayUnknown, required this.today});

  bool get hasBalance => accounts > 0;
  int get committed => commitments.fold(0, (a, c) => a + c.amount);
  int get available => known - committed;
  int get days => math.max(1, civilDays(today, until));
  /// Por dia até o próximo recebimento; null quando não sobra nada.
  int? get perDay => available > 0 ? available ~/ days : null;
  bool get estimated => known != informed;
}

/// Próximo recebimento previsto: a primeira receita recorrente ainda não confirmada a partir de hoje. Sem recorrentes de
/// receita, usa o dia de recebimento do orçamento. Renda variável sem previsão: null (a janela vai até o fim do mês).
NextIncome? nextIncome(Ledger l, Budget b, DateTime today) {
  final t = DateTime(today.year, today.month, today.day);
  final incomes = l.recurring.where((r) => r.active && r.kind == EntryKind.income).toList();
  if (incomes.isNotEmpty) {
    for (var i = 0; i < 3; i++) {
      final month = monthKey(DateTime(t.year, t.month + i, 1));
      final o = pendingIn(l, month).where((o) => o.recurring.kind == EntryKind.income && !o.date.isBefore(t)).firstOrNull;
      if (o != null) return NextIncome(o.date, o.recurring.amount, o.recurring.description);
    }
    return null;
  }
  if (b.incomeDay != null && b.income > 0) {
    final d = nextDue(b.incomeDay!, t);
    return NextIncome(d.date, b.income, 'Salário');
  }
  return null;
}

/// Gastos do dia a dia esperados até [until]: o que resta dos limites no mês (proporcional à janela) e, depois da virada
/// do mês, o limite cheio por dia. Sem limites, a média dos até 3 meses anteriores com registro (sem recorrentes, sem
/// dívidas). Sem nenhum dos dois, zero e [unknown] = true: a tela pede para definir limites.
({int amount, bool fromLimits, bool unknown}) everydayUntil(Ledger l, List<Movement> debtHistory, DateTime today, DateTime until) {
  final month = monthKey(today), dim = daysInMonthOf(month);
  final monthEnd = DateTime(today.year, today.month, dim).add(const Duration(days: 1));
  final inMonth = math.max(0, civilDays(today, until.isBefore(monthEnd) ? until : monthEnd));
  final after = math.max(0, civilDays(monthEnd, until));
  final leftInMonth = math.max(1, civilDays(today, monthEnd));
  if (l.limits.isNotEmpty) {
    final s = summarize(l, debtHistory, month);
    final remaining = l.limits.entries.fold(0, (a, e) => a + math.max(0, e.value - (s.spentBy[e.key] ?? 0)));
    final total = l.limits.values.fold(0, (a, v) => a + v);
    final part = (remaining * math.min(1, inMonth / leftInMonth)).round();
    return (amount: part + (total * after / 30).round(), fromLimits: true, unknown: false);
  }
  var sum = 0, months = 0;
  for (var i = 1; i <= 3; i++) {
    final m = addMonths(month, -i);
    var v = 0;
    for (final e in l.entries) {
      if (e.kind != EntryKind.expense || e.recurringId != null) continue;
      for (final x in splitsInMonth(e, m)) {
        if (x.categoryId != debtCategoryId) v += x.amount;
      }
    }
    if (v > 0) {
      sum += v;
      months++;
    }
  }
  if (months == 0) return (amount: 0, fromLimits: false, unknown: true);
  final daily = sum / months / 30;
  return (amount: (daily * (inMonth + after)).round(), fromLimits: false, unknown: false);
}

/// O cálculo completo. [reserveSavedThisMonth]: quanto já foi registrado como guardado no mês, para não reservar de novo.
CashOutlook outlook({required Ledger l, required List<CashAccount> accounts, required List<Debt> debts, required List<Movement> debtHistory, required Budget budget, required int reserveSavedThisMonth, required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  final counted = accounts.where((a) => a.counts).toList();
  final informed = counted.fold(0, (a, c) => a + c.balance);
  String? oldest;
  var adjust = 0;
  if (counted.isNotEmpty) {
    // Ajusta uma vez, a partir do saldo informado mais recente: o que veio antes já está nos saldos.
    final latest = counted.map((a) => a.updatedAt).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    oldest = counted.map((a) => a.updatedAt).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    adjust = movementSince(l, debtHistory, latest);
  }
  final next = nextIncome(l, budget, today);
  final month = monthKey(today);
  final monthEnd = DateTime(today.year, today.month, daysInMonthOf(month)).add(const Duration(days: 1));
  final until = next?.date ?? monthEnd;

  final out = <Commitment>[];
  // Contas e recorrentes de gasto ainda não confirmados: os vencidos do mês e os que vêm antes do recebimento.
  for (var i = 0; i < 3; i++) {
    final m = monthKey(DateTime(today.year, today.month + i, 1));
    if (monthStart(m).isAfter(until) || (i > 0 && !monthStart(m).isBefore(until))) break;
    for (final o in pendingIn(l, m)) {
      if (o.recurring.kind != EntryKind.expense || !o.date.isBefore(until)) continue;
      out.add(Commitment(o.recurring.description, o.recurring.amount, CommitKind.bill, date: o.date, overdue: o.date.isBefore(today)));
    }
  }
  // Parcelas de dívidas: a do mês, se ainda falta pagar (atrasada ou por vencer), e as do mês seguinte dentro da janela.
  for (final d in debts.where((d) => d.open && d.dueDay != null && d.minimum > 0)) {
    final need = math.min(d.minimum, d.balance);
    final paid = paidThisMonth(debtHistory, d.id, today);
    final due = dueInMonth(today.year, today.month, d.dueDay!);
    if (paid < need && due.isBefore(until)) out.add(Commitment(d.name, need - paid, CommitKind.debt, date: due, overdue: due.isBefore(today)));
    final nextDueDate = dueInMonth(today.month == 12 ? today.year + 1 : today.year, today.month == 12 ? 1 : today.month + 1, d.dueDay!);
    if (nextDueDate.isBefore(until)) out.add(Commitment(d.name, need, CommitKind.debt, date: nextDueDate));
  }
  // Reserva planejada do mês que ainda não foi guardada.
  final reserve = math.max(0, budget.reserve - reserveSavedThisMonth);
  if (reserve > 0) out.add(Commitment('Reserva planejada do mês', reserve, CommitKind.reserve));
  final every = everydayUntil(l, debtHistory, today, until);
  if (every.amount > 0) out.add(Commitment(every.fromLimits ? 'Gastos do dia a dia (o que resta dos limites)' : 'Gastos do dia a dia (média dos meses anteriores)', every.amount, CommitKind.everyday));
  out.sort((a, b) => (a.date ?? until).compareTo(b.date ?? until));

  return CashOutlook(
    known: informed + adjust, informed: informed, oldestUpdate: oldest, accounts: counted.length,
    excluded: accounts.where((a) => !a.counts).fold(0, (a, c) => a + c.balance),
    next: next, until: until, commitments: out, everydayFromLimits: every.fromLimits, everydayUnknown: every.unknown, today: today,
  );
}

/// "E se eu gastar X?": o que sobra, ou de onde sairia o que falta (primeiro o dia a dia, depois a reserva, depois as contas).
class SpendCheck {
  final int amount, left;
  final List<(String, int)> takenFrom; // o que deixaria de caber, em ordem
  const SpendCheck(this.amount, this.left, this.takenFrom);
  bool get fits => left >= 0;
}

SpendCheck checkSpend(CashOutlook o, int amount) {
  final left = o.available - amount;
  if (left >= 0) return SpendCheck(amount, left, const []);
  var short = -left;
  final taken = <(String, int)>[];
  for (final kind in [CommitKind.everyday, CommitKind.reserve, CommitKind.bill, CommitKind.debt]) {
    for (final c in o.commitments.where((c) => c.kind == kind)) {
      if (short <= 0) break;
      final t = math.min(short, c.amount);
      taken.add((c.label, t));
      short -= t;
    }
  }
  if (short > 0) taken.add(('Além de tudo o que está nas contas', short));
  return SpendCheck(amount, left, taken);
}
