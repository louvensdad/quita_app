/// Guardar: caixinhas com meta, movimentos auditáveis e projeção de rendimento. Domínio puro, centavos inteiros.
/// Registrar um valor guardado não move dinheiro: só anota o que a pessoa fez no banco dela.
library;

import 'dart:math' as math;

enum GoalKind { reserve, goal, investment }

String goalKindLabel(GoalKind k) => switch (k) {
      GoalKind.reserve => 'Reserva de emergência',
      GoalKind.goal => 'Objetivo',
      GoalKind.investment => 'Investimento',
    };

/// Ícones do kit aceitos para caixinhas.
const goalIcons = ['guardar', 'viagem', 'carro', 'moradia', 'curso', 'saude', 'negocio', 'equipamento', 'conquista', 'carteira', 'escudo'];

/// Prioridade da meta: 0 alta, 1 média, 2 baixa.
const priorityLabels = ['Alta', 'Média', 'Baixa'];

class SavingsGoal {
  final int id;
  String name;
  GoalKind kind;
  int target; // centavos; 0 = sem meta
  String icon;
  final String createdAt;
  String? remoteKey;

  /// Prazo no formato AAAA-MM (mês em que a pessoa quer ter o valor). null = sem prazo.
  String? deadline;

  /// 0 alta, 1 média, 2 baixa.
  int priority;

  /// Contribuição mensal planejada, em centavos. É plano, não dinheiro guardado.
  int monthly;

  /// Onde o dinheiro fica (banco ou instituição), informado pela pessoa.
  String? bank;

  SavingsGoal({required this.id, required this.name, required this.kind, required this.target, required this.icon, required this.createdAt, this.remoteKey, this.deadline, this.priority = 1, this.monthly = 0, this.bank});
  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'kind': kind.name, 'target': target, 'icon': icon, 'createdAt': createdAt, 'remoteKey': remoteKey,
        'deadline': deadline, 'priority': priority, 'monthly': monthly, 'bank': bank,
      };
  static SavingsGoal fromJson(Map<String, dynamic> j) => SavingsGoal(
      id: j['id'] as int, name: j['name'] as String, kind: GoalKind.values.byName(j['kind'] as String), target: j['target'] as int,
      icon: goalIcons.contains(j['icon']) ? j['icon'] as String : 'guardar', createdAt: j['createdAt'] as String, remoteKey: j['remoteKey'] as String?,
      deadline: j['deadline'] as String?, priority: ((j['priority'] as int?) ?? 1).clamp(0, 2), monthly: math.max(0, (j['monthly'] as int?) ?? 0), bank: j['bank'] as String?);

  /// Copia só os campos que existem apenas no aparelho (o servidor ainda não guarda prazo, prioridade, plano e banco).
  void keepLocal(SavingsGoal? old) {
    if (old == null) return;
    deadline = old.deadline;
    priority = old.priority;
    monthly = old.monthly;
    bank = old.bank;
  }
}

/// Movimento de caixinha. Valor com sinal: positivo guardou, negativo retirou.
/// Desfazer cria uma reversão com o valor oposto, ligada ao original; nada é apagado.
class SavingsMove {
  final int id, goalId, amount;
  final String date, createdAt;
  final String? note;
  final int? reverses;
  bool reversed;
  final String? remoteKey;
  SavingsMove({required this.id, required this.goalId, required this.amount, required this.date, required this.createdAt, this.note, this.reverses, this.reversed = false, this.remoteKey});
  bool get isReversal => reverses != null;
  Map<String, dynamic> toJson() => {'id': id, 'goalId': goalId, 'amount': amount, 'date': date, 'createdAt': createdAt, 'note': note, 'reverses': reverses, 'reversed': reversed, 'remoteKey': remoteKey};
  static SavingsMove fromJson(Map<String, dynamic> j) => SavingsMove(
      id: j['id'] as int, goalId: j['goalId'] as int, amount: j['amount'] as int, date: j['date'] as String, createdAt: j['createdAt'] as String,
      note: j['note'] as String?, reverses: j['reverses'] as int?, reversed: j['reversed'] as bool? ?? false, remoteKey: j['remoteKey'] as String?);
}

/// Parâmetros do simulador de rendimento (taxa em % ao mês).
class SavingsPlan {
  int monthly, months;
  double rate;
  SavingsPlan({this.monthly = 20000, this.rate = 0.8, this.months = 24});
  Map<String, dynamic> toJson() => {'monthly': monthly, 'rate': rate, 'months': months};
  static SavingsPlan fromJson(Map<String, dynamic> j) => SavingsPlan(monthly: j['monthly'] as int, rate: (j['rate'] as num).toDouble(), months: j['months'] as int);
}

/// Saldo registrado numa caixinha (soma dos movimentos, reversões incluídas).
int savedIn(List<SavingsMove> moves, int goalId) => moves.where((m) => m.goalId == goalId).fold(0, (a, m) => a + m.amount);

/// Reserva sugerida: de 3 a 6 meses das despesas essenciais.
({int min, int max}) reserveRange(int expenses) => (min: expenses * 3, max: expenses * 6);

/// Valor guardado mês a mês: rende sobre o saldo e recebe o aporte no fim do mês. Índice 0 = hoje.
List<int> project(int start, int monthly, double ratePct, int months) {
  final i = ratePct.clamp(0, 20) / 100, n = months.clamp(1, 600);
  final pts = [math.max(0, start)];
  var v = pts.first.toDouble();
  for (var m = 1; m <= n; m++) {
    v = v * (1 + i) + math.max(0, monthly);
    pts.add(v.round());
  }
  return pts;
}

/// Meses para alcançar a meta só com aportes (sem rendimento, para não prometer ganho). null sem aporte.
int? monthsToTarget(int saved, int target, int monthly) {
  if (target <= 0) return null;
  if (saved >= target) return 0;
  if (monthly <= 0) return null;
  return ((target - saved) / monthly).ceil();
}
