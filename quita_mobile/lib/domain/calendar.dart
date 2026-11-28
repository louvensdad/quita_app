/// Calendário de caixa: vencimentos, dia de recebimento e pagamentos registrados. Domínio puro.
library;

import 'dart:math' as math;

import 'model.dart';

enum CalKind { income, due, paid }

class CalItem {
  final CalKind kind;
  final String name;
  final int amount; // centavos
  final int? debtId;
  final bool essential;
  const CalItem(this.kind, this.name, this.amount, {this.debtId, this.essential = false});
}

class MonthCalendar {
  final int year, month, daysInMonth;
  /// Coluna do dia 1 com a semana começando no domingo (0 = domingo).
  final int firstWeekday;
  final Map<int, List<CalItem>> days;
  /// Parcelas por semana do mês (dias 1–7, 8–14, 15–21, 22–28, 29 em diante).
  final List<int> weeks;
  final int heaviest;
  const MonthCalendar(this.year, this.month, this.daysInMonth, this.firstWeekday, this.days, this.weeks, this.heaviest);
  List<CalItem> on(int day) => days[day] ?? const [];
}

/// Monta o mês [month] (1..12). Vencimento 29 a 31 vai para o último dia em meses menores.
/// Pagamentos revertidos não aparecem. Recebimento é só referência: não é saldo de conta.
MonthCalendar monthCalendar(List<Debt> debts, Budget budget, List<Movement> history, int year, int month) {
  final dim = daysIn(year, month);
  final days = <int, List<CalItem>>{};
  void put(int day, CalItem it) => (days[day] ??= []).add(it);
  if (budget.incomeDay != null && budget.income > 0) put(math.min(budget.incomeDay!, dim), CalItem(CalKind.income, 'Recebimento de referência', budget.income));
  for (final d in debts.where((d) => d.open && d.dueDay != null)) {
    put(math.min(d.dueDay!, dim), CalItem(CalKind.due, d.name, math.min(d.minimum, d.balance), debtId: d.id, essential: d.essential));
  }
  final key = '$year-${month.toString().padLeft(2, '0')}';
  for (final h in history.where((h) => h.kind == MoveKind.payment && !h.reversed && h.date.startsWith(key))) {
    put(parseIso(h.date).day, CalItem(CalKind.paid, h.debtName, h.amount, debtId: h.debtId));
  }
  final weeks = List<int>.filled(5, 0);
  days.forEach((day, items) {
    for (final it in items) {
      if (it.kind == CalKind.due) weeks[math.min(4, (day - 1) ~/ 7)] += it.amount;
    }
  });
  var heaviest = 0;
  for (var i = 1; i < 5; i++) {
    if (weeks[i] > weeks[heaviest]) heaviest = i;
  }
  return MonthCalendar(year, month, dim, DateTime(year, month, 1).weekday % 7, days, weeks, heaviest);
}
