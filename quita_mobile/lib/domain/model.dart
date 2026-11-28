/// Entidades e regras de apresentação puras (porte do model.js). Sem Flutter, sem rede.
library;

import 'dart:math' as math;

import '../core/money.dart';
import 'engine.dart';

const monthsShort = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const monthsFull = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const weekdaysFull = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];
const staleDays = 35;

String _p2(int n) => n.toString().padLeft(2, '0');
String isoDate(DateTime d) => '${d.year}-${_p2(d.month)}-${_p2(d.day)}';
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime parseIso(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String brDate(String iso) {
  final d = parseIso(iso);
  return '${_p2(d.day)}/${_p2(d.month)}/${d.year}';
}

/// Dias do mês (month 1..12).
int daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

/// Vencimento num mês: o dia 31 vira o último dia dos meses menores.
DateTime dueInMonth(int year, int month, int day) => DateTime(year, month, math.min(day, daysIn(year, month)));

/// Próximo vencimento a partir de hoje (inclusive).
({DateTime date, int days}) nextDue(int day, DateTime now) {
  final t = dayOf(now);
  var date = dueInMonth(t.year, t.month, day);
  if (date.isBefore(t)) date = dueInMonth(t.month == 12 ? t.year + 1 : t.year, t.month == 12 ? 1 : t.month + 1, day);
  return (date: date, days: civilDays(t, date));
}

/// Diferença em dias civis, imune a horário de verão (compara datas em UTC).
int civilDays(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String monthLabel(DateTime d) => '${monthsShort[d.month - 1]}/${d.year}';

/// Mês em que termina um plano de [months] meses, contando o mês atual como o mês 1.
String endLabel(int months, DateTime now) => monthLabel(DateTime(now.year, now.month + math.max(0, months - 1), 1));

int? daysSince(String? iso, DateTime now) => iso == null ? null : civilDays(parseIso(iso), now);

class Debt {
  final int id;
  String name;
  int balance; // centavos
  double? rate; // % ao mês, null = não informada
  int minimum; // centavos
  int? dueDay;
  bool essential;
  String? confirmedAt; // data civil yyyy-mm-dd
  final String createdAt;
  /// Chave na conta (importKey ou id do servidor), quando veio de lá ou já foi enviada. Evita duplicar na sincronização.
  String? remoteKey;
  Debt({required this.id, required this.name, required this.balance, this.rate, required this.minimum, this.dueDay, this.essential = false, this.confirmedAt, required this.createdAt, this.remoteKey});
  bool get open => balance > 0;
  EngineDebt toEngine({int tier = 0}) => EngineDebt(id: id, name: name, balance: balance, rate: rate, minimum: minimum, essential: essential, tier: tier);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'balance': balance, 'rate': rate, 'minimum': minimum, 'dueDay': dueDay, 'essential': essential, 'confirmedAt': confirmedAt, 'createdAt': createdAt, 'remoteKey': remoteKey};
  static Debt fromJson(Map<String, dynamic> j) => Debt(
      id: j['id'] as int, name: j['name'] as String, balance: j['balance'] as int, rate: (j['rate'] as num?)?.toDouble(), minimum: j['minimum'] as int,
      dueDay: j['dueDay'] as int?, essential: j['essential'] as bool? ?? false, confirmedAt: j['confirmedAt'] as String?, createdAt: j['createdAt'] as String, remoteKey: j['remoteKey'] as String?);
}

enum MoveKind { payment, adjustment, reversal }

/// Evento auditável. Pagamento registrado não é transferência; ajuste de saldo não é pagamento.
/// Desfazer cria um evento de reversão ligado ao original, sem apagar nada.
class Movement {
  final int id, debtId, amount; // pagamento: positivo; ajuste: diferença do saldo (com sinal)
  final String debtName, date; // data civil do fato
  final MoveKind kind;
  final String? note;
  final int? reverses;
  bool reversed;
  final String createdAt;
  final String? remoteKey; // chave do registro na conta
  Movement({required this.id, required this.debtId, required this.debtName, required this.kind, required this.amount, required this.date, this.note, this.reverses, this.reversed = false, required this.createdAt, this.remoteKey});
  Map<String, dynamic> toJson() => {'id': id, 'debtId': debtId, 'debtName': debtName, 'kind': kind.name, 'amount': amount, 'date': date, 'note': note, 'reverses': reverses, 'reversed': reversed, 'createdAt': createdAt, 'remoteKey': remoteKey};
  static Movement fromJson(Map<String, dynamic> j) => Movement(
      id: j['id'] as int, debtId: j['debtId'] as int, debtName: j['debtName'] as String, kind: MoveKind.values.byName(j['kind'] as String), amount: j['amount'] as int,
      date: j['date'] as String, note: j['note'] as String?, reverses: j['reverses'] as int?, reversed: j['reversed'] as bool? ?? false, createdAt: j['createdAt'] as String, remoteKey: j['remoteKey'] as String?);
}

class Budget {
  int income, expenses, reserve, plan; // centavos por mês
  int? incomeDay;
  Budget({this.income = 0, this.expenses = 0, this.reserve = 0, this.plan = 0, this.incomeDay});
  /// Disponível = renda líquida menos essenciais menos reserva planejada.
  int get available => math.max(0, income - expenses - reserve);
  /// Margem = renda − essenciais − reserva − valor mensal do plano. Pode ser negativa.
  int get margin => income - expenses - reserve - plan;
  Map<String, dynamic> toJson() => {'income': income, 'expenses': expenses, 'reserve': reserve, 'plan': plan, 'incomeDay': incomeDay};
  static Budget fromJson(Map<String, dynamic> j) => Budget(income: j['income'] as int, expenses: j['expenses'] as int, reserve: j['reserve'] as int, plan: j['plan'] as int, incomeDay: j['incomeDay'] as int?);
}

/// Pagamentos válidos (não revertidos) de uma dívida no mês civil de [now].
int paidThisMonth(List<Movement> history, int debtId, DateTime now) {
  final key = isoDate(now).substring(0, 7);
  return history.where((h) => h.debtId == debtId && h.kind == MoveKind.payment && !h.reversed && h.date.startsWith(key)).fold(0, (a, h) => a + h.amount);
}

/// Total pago registrado para uma dívida (sem os revertidos).
int paidFor(List<Movement> history, int debtId) => history.where((h) => h.debtId == debtId && h.kind == MoveKind.payment && !h.reversed).fold(0, (a, h) => a + h.amount);

enum DebtStatus { ok, late, paid }

/// Atrasada: o vencimento deste mês passou e os pagamentos registrados no mês não cobrem a parcela.
DebtStatus debtStatus(Debt d, List<Movement> history, DateTime now) {
  if (!d.open) return DebtStatus.paid;
  if (d.dueDay == null) return DebtStatus.ok;
  final due = dueInMonth(now.year, now.month, d.dueDay!);
  if (!dayOf(now).isAfter(due)) return DebtStatus.ok;
  final need = math.min(d.minimum, d.balance);
  return need > 0 && paidThisMonth(history, d.id, now) < need ? DebtStatus.late : DebtStatus.ok;
}

/// Importante (pode faltar dinheiro para algo essencial), atenção (risco de passar do orçamento) e informativo.
enum AlertLevel { danger, warn, info }

String alertLevelLabel(AlertLevel l) => switch (l) {
      AlertLevel.danger => 'Importante',
      AlertLevel.warn => 'Atenção',
      AlertLevel.info => 'Informativo',
    };

/// Assunto do aviso. A pessoa escolhe quais assuntos quer receber.
enum AlertGroup { debts, budget, cash, limits, trends, subscriptions, installments, savings, goals }

String alertGroupLabel(AlertGroup g) => switch (g) {
      AlertGroup.debts => 'Vencimentos e dívidas',
      AlertGroup.budget => 'Orçamento do mês',
      AlertGroup.cash => 'Risco de faltar dinheiro',
      AlertGroup.limits => 'Limites por categoria',
      AlertGroup.trends => 'Gastos acima do normal',
      AlertGroup.subscriptions => 'Cobranças que se repetem',
      AlertGroup.installments => 'Compras parceladas',
      AlertGroup.savings => 'Oportunidades de economizar',
      AlertGroup.goals => 'Metas fora do prazo',
    };

class QuitaAlert {
  final String id, title, text;
  final AlertLevel level;
  final AlertGroup group;
  /// Resumo dos números do aviso. Dispensado, ele só volta quando a assinatura muda (informação nova).
  final String signature;
  final String? action; // budget | debts | plan | debt:<id> | money | category:<id> | recurring | entries | goal:<id>
  final String? actionLabel;
  const QuitaAlert(this.id, this.level, this.title, this.text, {this.action, this.actionLabel, this.group = AlertGroup.debts, this.signature = ''});
}

/// O que exige atenção vem antes de qualquer mensagem positiva.
List<QuitaAlert> alerts(List<Debt> debts, Budget b, List<Movement> history, DateTime now) {
  final out = <QuitaAlert>[];
  final act = debts.where((d) => d.open).toList();
  final av = b.available, mins = act.fold(0, (a, d) => a + d.minimum);
  if (b.income > 0 && b.expenses + b.reserve > b.income) {
    out.add(QuitaAlert('essential-over', AlertLevel.danger, 'Essencial e reserva passam da renda', 'Renda de ${brl(b.income)} e essencial mais reserva de ${brl(b.expenses + b.reserve)}. Revise os valores antes de assumir pagamentos.', action: 'budget', actionLabel: 'Revisar orçamento', group: AlertGroup.budget, signature: '${b.income}|${b.expenses}|${b.reserve}|${b.plan}|$mins'));
  }
  if (act.isNotEmpty && mins > av) {
    out.add(QuitaAlert('mins-over', AlertLevel.danger, 'As parcelas não cabem no mês', 'As parcelas somam ${brl(mins)} e o disponível é ${brl(av)}. Faltam ${brl(mins - av)}. Revise o orçamento ou negocie.', action: 'budget', actionLabel: 'Revisar orçamento', group: AlertGroup.budget, signature: '${b.income}|${b.expenses}|${b.reserve}|${b.plan}|$mins'));
  }
  if (act.isNotEmpty && b.plan > av && mins <= av) {
    out.add(QuitaAlert('budget-over', AlertLevel.warn, 'O plano usa mais que o disponível', 'O plano de ${brl(b.plan)} passa ${brl(b.plan - av)} do que sobra depois do essencial e da reserva.', action: 'budget', actionLabel: 'Ajustar valores', group: AlertGroup.budget, signature: '${b.income}|${b.expenses}|${b.reserve}|${b.plan}|$mins'));
  }
  if (act.isNotEmpty && b.plan < mins && mins <= av) {
    out.add(QuitaAlert('budget-below-min', AlertLevel.warn, 'O plano paga menos que as parcelas', 'Parcelas somam ${brl(mins)} e o plano é de ${brl(b.plan)}. A projeção não inclui multas nem atrasos.', action: 'plan', actionLabel: 'Ver o plano', group: AlertGroup.budget, signature: '${b.income}|${b.expenses}|${b.reserve}|${b.plan}|$mins'));
  }
  final unk = act.where((d) => d.rate == null).length;
  if (unk > 0) {
    out.add(QuitaAlert('unknown-rate', AlertLevel.warn, unk == 1 ? 'Uma dívida está sem taxa de juros' : '$unk dívidas estão sem taxa de juros', 'Taxa não informada não é taxa zero. A previsão é um cenário otimista até você informar a taxa.', action: 'debts', actionLabel: 'Completar dados', signature: unk.toString()));
  }
  for (final g in diagnose(act.map((d) => d.toEngine()).toList())) {
    final d = act.firstWhere((x) => x.id == g.id);
    if (g.rateKnown && d.minimum > 0 && !g.minimumCoversInterest) {
      out.add(QuitaAlert('no-amort-${d.id}', AlertLevel.warn, 'Só os juros de ${d.name} já passam da parcela', 'Juros estimados de ${brl(g.monthlyInterest)} por mês contra parcela de ${brl(d.minimum)}. Sem pagar mais que a parcela, o saldo não cai.', action: 'debt:${d.id}', actionLabel: 'Ver a dívida', signature: '${d.minimum}|${g.monthlyInterest}'));
    }
  }
  for (final d in act) {
    if (debtStatus(d, history, now) == DebtStatus.late) {
      out.add(QuitaAlert('late-${d.id}', AlertLevel.danger, '${d.name}: vencimento do dia ${d.dueDay} passou', 'Não há pagamento registrado neste mês que cubra a parcela de ${brl(d.minimum)}. Se já pagou, registre o pagamento.', action: 'debt:${d.id}', actionLabel: 'Registrar pagamento', signature: '${isoDate(now).substring(0, 7)}|${paidThisMonth(history, d.id, now)}'));
    } else if (d.dueDay != null) {
      final nd = nextDue(d.dueDay!, now);
      if (nd.days <= 7 && paidThisMonth(history, d.id, now) < math.min(d.minimum, d.balance)) {
        out.add(QuitaAlert('due-${d.id}', AlertLevel.info, '${d.name} vence ${nd.days == 0 ? 'hoje' : nd.days == 1 ? 'amanhã' : 'em ${nd.days} dias'}', 'Parcela de ${brl(d.minimum)} no dia ${d.dueDay}. Registre o pagamento quando fizer.', action: 'debt:${d.id}', actionLabel: 'Ver a dívida', signature: isoDate(now).substring(0, 7)));
      }
    }
  }
  final stale = act.where((d) => (daysSince(d.confirmedAt, now) ?? 0) > staleDays).length;
  if (stale > 0) {
    out.add(QuitaAlert('stale', AlertLevel.info, stale == 1 ? 'Um saldo pode estar desatualizado' : '$stale saldos podem estar desatualizados', 'Última confirmação há mais de $staleDays dias. Confira com o credor e use "Confirmar saldo".', action: 'debts', actionLabel: 'Conferir saldos', signature: '$stale|${isoDate(now).substring(0, 7)}'));
  }
  out.sort((a, b) => a.level.index.compareTo(b.level.index));
  return out;
}
