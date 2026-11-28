/// Conversão entre os dados deste aparelho e o formato da conta (API do backend Java).
/// Enviar usa POST /api/v1/data/import, que é idempotente por importKey: repetir não duplica.
/// Trazer usa GET /api/v1/data/export e vira uma cópia local, revisada antes de substituir.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../domain/decisions.dart';
import '../domain/engine.dart';
import '../domain/model.dart';
import '../domain/savings.dart';
import 'app_state.dart';

String _kindOut(GoalKind k) => switch (k) {
      GoalKind.reserve => 'reserva',
      GoalKind.goal => 'objetivo',
      GoalKind.investment => 'investimento',
    };

GoalKind _kindIn(String? k) => switch (k) {
      'reserva' => GoalKind.reserve,
      'investimento' => GoalKind.investment,
      _ => GoalKind.goal,
    };

String _cut(String s, int max) => s.trim().length <= max ? s.trim() : s.trim().substring(0, max);

/// Chaves estáveis: a da conta, se o item veio de lá; senão uma chave desta instalação.
String debtKey(AppState st, Debt d) => d.remoteKey ?? 'mobile:${st.installId}:debt:${d.id}';
String paymentKey(AppState st, Movement m) => m.remoteKey ?? 'mobile:${st.installId}:pay:${m.id}';
String goalKey(AppState st, SavingsGoal g) => g.remoteKey ?? 'mobile:${st.installId}:goal:${g.id}';
String moveKey(AppState st, SavingsMove m) => m.remoteKey ?? 'mobile:${st.installId}:move:${m.id}';

/// Corpo do POST /data/import. Só pagamentos válidos (não desfeitos) e datas até hoje; reversões de caixinha
/// entram como movimentos opostos, então o saldo de cada caixinha na conta fica igual ao daqui.
Map<String, dynamic> buildImportPayload(AppState st) {
  final today = st.today;
  final debtKeys = {for (final d in st.debts) d.id: debtKey(st, d)};
  final goalKeys = {for (final g in st.goals) g.id: goalKey(st, g)};
  final b = st.budget;
  return {
    'budget': b.income > 0 ? {'incomeCents': b.income, 'essentialsCents': b.expenses, 'reserveCents': b.reserve, 'payDay': b.incomeDay} : null,
    'debts': [
      for (final d in st.debts)
        {
          'importKey': debtKeys[d.id],
          'name': _cut(d.name, 120),
          'balanceCents': d.balance,
          'monthlyRate': d.rate == null ? null : math.min(100, d.rate!),
          'minimumCents': d.minimum,
          'dueDay': d.dueDay,
          'essentialRisk': d.essential,
          'confirmedAt': d.confirmedAt != null && d.confirmedAt!.compareTo(today) <= 0 ? d.confirmedAt : null,
        },
    ],
    'payments': [
      for (final m in st.history)
        if (m.kind == MoveKind.payment && !m.reversed && m.amount > 0 && m.date.compareTo(today) <= 0 && debtKeys.containsKey(m.debtId))
          {'importKey': paymentKey(st, m), 'debtImportKey': debtKeys[m.debtId], 'amountCents': m.amount, 'paidOn': m.date},
    ],
    'savingsGoals': [
      for (final g in st.goals) {'importKey': goalKeys[g.id], 'name': _cut(g.name, 60), 'kind': _kindOut(g.kind), 'targetCents': g.target},
    ],
    'savingsMoves': [
      for (final m in st.savingsMoves)
        if (m.amount != 0 && m.date.compareTo(today) <= 0 && goalKeys.containsKey(m.goalId))
          {'importKey': moveKey(st, m), 'goalImportKey': goalKeys[m.goalId], 'amountCents': m.amount, 'movedOn': m.date},
    ],
  };
}

String _date(Object? v) => v == null ? '' : v.toString().substring(0, math.min(10, v.toString().length));
int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double? _dbl(Object? v) => v == null ? null : v is num ? v.toDouble() : double.tryParse('$v');
List<Map<String, dynamic>> _rows(Object? v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];

/// Converte a exportação da conta (formato "quita-conta-v1") numa cópia no formato local, para revisar e aplicar.
/// [keep] mantém configurações deste aparelho (tema, ícones das caixinhas, lembretes).
String exportToLocalJson(Map<String, dynamic> e, AppState keep) {
  if (e['format'] != 'quita-conta-v1') throw const FormatException('Exportação da conta em formato desconhecido.');
  var seq = 1;
  final now = keep.now.toIso8601String(), today = keep.today;
  final debtIds = <String, int>{}, debtNames = <int, String>{};
  final debts = <Map<String, dynamic>>[];
  for (final d in _rows(e['debts'])) {
    if (d['status'] == 'DELETED') continue;
    final id = seq++;
    debtIds['${d['id']}'] = id;
    debtNames[id] = '${d['name']}';
    debts.add(Debt(
      id: id, name: '${d['name']}', balance: _int(d['balance_cents']), rate: _dbl(d['monthly_rate']), minimum: _int(d['minimum_cents']),
      dueDay: d['due_day'] == null ? null : _int(d['due_day']), essential: d['essential_risk'] == true,
      confirmedAt: d['confirmed_at'] == null ? null : _date(d['confirmed_at']), createdAt: _date(d['created_at']).isEmpty ? today : _date(d['created_at']),
      remoteKey: '${d['import_key'] ?? d['id']}',
    ).toJson());
  }
  final history = <Map<String, dynamic>>[];
  for (final p in _rows(e['payments'])) {
    final debtId = debtIds['${p['debt_id']}'];
    if (debtId == null || p['source'] == 'REVERSAL') continue;
    history.add(Movement(
      id: seq++, debtId: debtId, debtName: debtNames[debtId]!, kind: MoveKind.payment, amount: _int(p['amount_cents']), date: _date(p['paid_on']),
      reversed: p['status'] == 'REVERSED', createdAt: '${p['created_at'] ?? now}', remoteKey: '${p['idempotency_key'] ?? p['id']}', note: 'Da conta',
    ).toJson());
  }
  for (final a in _rows(e['balanceAdjustments'])) {
    final debtId = debtIds['${a['debt_id']}'];
    if (debtId == null || a['source'] == 'REVERSAL') continue;
    history.add(Movement(
      id: seq++, debtId: debtId, debtName: debtNames[debtId]!, kind: MoveKind.adjustment, amount: _int(a['new_cents']) - _int(a['previous_cents']),
      date: _date(a['adjusted_on']), reversed: a['status'] == 'REVERSED', createdAt: '${a['created_at'] ?? now}', note: 'Correção de saldo na conta',
    ).toJson());
  }
  history.sort((a, b) => '${a['date']}${a['createdAt']}'.compareTo('${b['date']}${b['createdAt']}'));

  // Ícone, prazo, prioridade, plano e banco só existem no aparelho: são mantidos pela chave da caixinha.
  final oldGoals = {for (final g in keep.goals) goalKey(keep, g): g};
  final goalIds = <String, int>{};
  final goals = <Map<String, dynamic>>[];
  for (final g in _rows(e['savingsGoals'])) {
    final id = seq++, key = '${g['import_key'] ?? g['id']}', kind = _kindIn(g['kind'] as String?);
    goalIds['${g['id']}'] = id;
    final goal = SavingsGoal(id: id, name: '${g['name']}', kind: kind, target: _int(g['target_cents']), icon: oldGoals[key]?.icon ?? (kind == GoalKind.reserve ? 'escudo' : 'guardar'), createdAt: _date(g['created_at']), remoteKey: key)
      ..keepLocal(oldGoals[key]);
    goals.add(goal.toJson());
  }
  final moves = <Map<String, dynamic>>[];
  for (final m in _rows(e['savingsMoves'])) {
    final goalId = goalIds['${m['goal_id']}'];
    if (goalId == null) continue;
    moves.add(SavingsMove(id: seq++, goalId: goalId, amount: _int(m['amount_cents']), date: _date(m['moved_on']), createdAt: '${m['created_at'] ?? now}', remoteKey: '${m['idempotency_key'] ?? m['id']}').toJson());
  }

  final scenarios = <Map<String, dynamic>>[];
  for (final s in _rows(e['scenarios']).take(AppState.maxScenarios)) {
    try {
      final p = (jsonDecode('${s['parameters']}') as Map).cast<String, dynamic>();
      scenarios.add(Scenario(
        id: seq++, name: '${s['name']}', monthly: _int(p['budgetCents']), extra: _int(p['extraCents']), method: p['method'] == 'avalanche' ? Method.avalanche : Method.snow,
        events: [
          for (final a in _rows(p['adjustments']))
            LabEvent(inflow: _int(a['amountCents']) >= 0, amount: _int(a['amountCents']).abs(), from: _int(a['from']), len: math.max(1, _int(a['to']) - _int(a['from']) + 1)),
        ],
        createdAt: _date(s['created_at']),
      ).toJson());
    } catch (_) {
      // Cenário com parâmetros que este app não entende fica só na conta.
    }
  }

  final b = e['budget'] is Map ? (e['budget'] as Map).cast<String, dynamic>() : null;
  final plans = _rows(e['plans']);
  final lastPlan = plans.isEmpty ? null : plans.last;
  final budget = Budget(
    income: b == null ? keep.budget.income : _int(b['income_cents']),
    expenses: b == null ? keep.budget.expenses : _int(b['essentials_cents']),
    reserve: b == null ? keep.budget.reserve : _int(b['reserve_cents']),
    plan: lastPlan == null ? keep.budget.plan : _int(lastPlan['budget_cents']),
    incomeDay: b == null ? keep.budget.incomeDay : (b['pay_day'] == null ? null : _int(b['pay_day'])),
  );
  final sp = e['savingsPlan'] is Map ? (e['savingsPlan'] as Map).cast<String, dynamic>() : null;
  final profile = e['profile'] is Map ? (e['profile'] as Map).cast<String, dynamic>() : const <String, dynamic>{};

  return jsonEncode({
    'version': 3, 'onboarded': true, 'demo': false,
    'name': (profile['display_name'] as String?)?.trim().isNotEmpty == true ? (profile['display_name'] as String).trim() : keep.name,
    'theme': keep.themeMode.name, 'privacy': keep.privacy,
    // A conta só conhece bola de neve e avalanche; a inteligente escolhida aqui é mantida.
    'method': keep.method == Method.smart || lastPlan == null ? keep.method.name : lastPlan['strategy'] == 'avalanche' ? 'avalanche' : 'snow',
    'budget': budget.toJson(), 'debts': debts, 'history': history,
    'goals': goals, 'savingsMoves': moves,
    'savingsPlan': sp == null ? keep.savingsPlan.toJson() : SavingsPlan(monthly: _int(sp['monthly_cents']), rate: _dbl(sp['monthly_rate']) ?? 0, months: math.max(1, _int(sp['months']))).toJson(),
    'scenarios': scenarios,
    // Propostas são anotações deste aparelho: seguem a dívida de mesmo nome; as de dívidas que não vieram saem.
    'proposals': [
      for (final p in keep.proposals)
        if (debtNames.entries.where((n) => n.value.trim().toLowerCase() == p.debtName.trim().toLowerCase()).firstOrNull case final n?)
          Proposal(id: seq++, debtId: n.key, debtName: n.value, date: p.date, cash: p.cash, entry: p.entry, parcel: p.parcel, installments: p.installments, note: p.note).toJson(),
    ],
    // Lançamentos ainda não existem na conta: ficam os deste aparelho.
    'ledger': keep.ledger.toJson(),
    'seq': seq + 1,
  });
}
