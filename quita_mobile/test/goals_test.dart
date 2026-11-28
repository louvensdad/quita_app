import 'package:flutter_test/flutter_test.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/data/sync_mapping.dart';
import 'package:quita/domain/engine.dart';
import 'package:quita/domain/goals.dart';
import 'package:quita/domain/ledger.dart';
import 'package:quita/domain/model.dart';
import 'package:quita/domain/savings.dart';

final now = DateTime(2026, 11, 20, 10);
int _id = 1;

Entry inc(String date, int amount, {String cat = 'salario'}) =>
    Entry(id: _id++, kind: EntryKind.income, amount: amount, date: date, description: '', splits: [Split(cat, amount)], createdAt: '2026-01-01T00:00:00');

SavingsGoal goal({int target = 500000, String? deadline, int monthly = 0, GoalKind kind = GoalKind.goal, int priority = 1}) =>
    SavingsGoal(id: 7, name: 'Viagem', kind: kind, target: target, icon: 'viagem', createdAt: '2026-11-01', deadline: deadline, monthly: monthly, priority: priority);

void main() {
  group('prazo e contribuição', () {
    test('R\$ 5.000 para daqui a 10 meses: R\$ 500 por mês; com parte guardada, divide só o que falta', () {
      expect(monthsUntil('2027-09', now), 10);
      expect(neededMonthly(0, 500000, '2027-09', now), 50000);
      expect(neededMonthly(150000, 500000, '2027-09', now), 35000);
      expect(neededMonthly(0, 100000, '2027-02', now), 33400, reason: 'arredonda para cima em reais: 1000/3 = 333,33 → 334');
      expect(neededMonthly(0, 500000, null, now), isNull, reason: 'sem prazo não há sugestão');
      expect(neededMonthly(600000, 500000, '2027-09', now), 0);
      expect(neededMonthly(0, 90000, '2026-11', now), 90000, reason: 'prazo no mês atual: falta tudo neste mês');
    });

    test('estado da meta: no ritmo, atrasada, sem plano, prazo vencido, alcançada', () {
      expect(progressOf(goal(deadline: '2027-09', monthly: 50000), 0, now).status, GoalStatus.onTrack);
      final behind = progressOf(goal(deadline: '2027-09', monthly: 25000), 0, now);
      expect(behind.status, GoalStatus.behind);
      expect(behind.months, 20);
      expect(reachLabel(behind, now), 'jun/2028');
      expect(goalStatusText(goal(deadline: '2027-09', monthly: 25000), behind, now), contains('depois do prazo (set/2027)'));
      expect(goalStatusText(goal(deadline: '2027-09', monthly: 25000), behind, now), contains('R\$ 500,00 por mês'));
      expect(progressOf(goal(deadline: '2027-09'), 0, now).status, GoalStatus.noPlan);
      expect(progressOf(goal(deadline: '2026-10', monthly: 1000), 0, now).status, GoalStatus.late);
      expect(progressOf(goal(deadline: '2026-10'), 500000, now).status, GoalStatus.reached);
      expect(progressOf(goal(target: 0), 1000, now).status, GoalStatus.noTarget);
      expect(progressOf(goal(monthly: 10000), 0, now).status, GoalStatus.onTrack, reason: 'sem prazo, qualquer ritmo serve');
    });

    test('planejado não vira guardado: o progresso usa só o registrado', () {
      final p = progressOf(goal(deadline: '2027-09', monthly: 50000), 0, now);
      expect(p.saved, 0);
      expect(p.ratio, 0);
      expect(p.rest, 500000);
    });
  });

  group('reserva conforme a renda', () {
    test('renda parecida: 3 meses; renda que varia: 6 meses; sem dados: 4, com a faixa explicada', () {
      final b = Budget(income: 300000, expenses: 200000);
      final fixed = Ledger(entries: [inc('2026-08-05', 300000), inc('2026-09-05', 300000), inc('2026-10-05', 310000)]);
      final s1 = reserveSuggestion(budget: b, l: fixed, history: const [], now: now)!;
      expect(s1.income, IncomeKind.fixed);
      expect(s1.target, 600000, reason: 'R\$ 2.000 × 3 = R\$ 6.000, como no exemplo do documento');

      final variable = Ledger(entries: [inc('2026-08-05', 180000), inc('2026-09-05', 320000), inc('2026-10-05', 250000, cat: 'renda-extra')]);
      final s2 = reserveSuggestion(budget: b, l: variable, history: const [], now: now)!;
      expect(s2.income, IncomeKind.variable);
      expect(s2.months, 6);
      expect(s2.reason, contains('muda de um mês para outro'));

      final s3 = reserveSuggestion(budget: b, l: Ledger(), history: const [], now: now)!;
      expect(s3.income, IncomeKind.unknown);
      expect(s3.months, 4);
      expect(s3.reason, contains('de 3 a 6 meses'));
    });

    test('recebimento semanal conta como renda variável; sem essenciais usa a média gasta; sem nada, não sugere', () {
      final weekly = Ledger(recurring: [Recurring(id: 1, kind: EntryKind.income, description: 'Corridas', categoryId: 'renda-extra', amount: 60000, day: 5, freq: Freq.weekly)]);
      expect(incomeKind(weekly, const [], now), IncomeKind.variable);
      final spent = Ledger(entries: [
        Entry(id: 1, kind: EntryKind.expense, amount: 150000, date: '2026-09-10', description: '', splits: [const Split('alimentacao', 150000)], createdAt: 'x'),
        Entry(id: 2, kind: EntryKind.expense, amount: 250000, date: '2026-10-10', description: '', splits: [const Split('alimentacao', 250000)], createdAt: 'x'),
      ]);
      final s = reserveSuggestion(budget: Budget(), l: spent, history: const [], now: now)!;
      expect(s.fromBudget, isFalse);
      expect(s.essentials, 200000);
      expect(reserveSuggestion(budget: Budget(), l: Ledger(), history: const [], now: now), isNull);
    });
  });

  group('guardar ou quitar', () {
    final card = Debt(id: 1, name: 'Cartão', balance: 300000, rate: 9.5, minimum: 20000, createdAt: '2026-01-01');
    final budget = Budget(income: 400000, expenses: 250000, plan: 40000);

    test('o mesmo valor dividido de quatro formas: mais nas dívidas quita antes e paga menos juros; a meta espera', () {
      final d = goalDecision(goal: goal(deadline: '2027-09'), saved: 0, amount: 50000, debts: [card], budget: budget, method: Method.snow, otherGoalsMonthly: 0)!;
      expect(d.choices.map((c) => c.kind), ChoiceKind.values);
      final keep = d.of(ChoiceKind.keep), small = d.of(ChoiceKind.small), split = d.of(ChoiceKind.split), payoff = d.of(ChoiceKind.payoff);
      expect([keep.toGoal, small.toGoal, split.toGoal, payoff.toGoal], [50000, 12500, 25000, 0]);
      for (final c in d.choices) {
        expect(c.toGoal + c.toDebts, 50000, reason: 'nada aparece do nada');
      }
      expect(keep.goalMonths, 10);
      expect(payoff.debtMonths, lessThan(keep.debtMonths));
      expect(payoff.interest, lessThan(split.interest));
      expect(split.interest, lessThan(keep.interest));
      expect(payoff.goalMonths, greaterThan(payoff.debtMonths), reason: 'a meta começa depois da quitação');
      expect(d.suggested, ChoiceKind.payoff, reason: '9,5% ao mês: quitar antes sai mais barato');
      expect(d.why, contains('9,5% ao mês'));
      expect(d.room, 110000);
      expect(d.fits, isTrue);
    });

    test('reserva ainda pequena: sugere guardar um pouco; parcelas mínimas sem cobertura: sugere cobrir antes', () {
      final r = goalDecision(goal: goal(kind: GoalKind.reserve, target: 750000), saved: 50000, amount: 40000, debts: [card], budget: budget, method: Method.snow, otherGoalsMonthly: 0)!;
      expect(r.suggested, ChoiceKind.small);
      final tight = goalDecision(goal: goal(), saved: 0, amount: 40000, debts: [card], budget: Budget(income: 400000, expenses: 250000, plan: 10000), method: Method.snow, otherGoalsMonthly: 0)!;
      expect(tight.minimumsCovered, isFalse);
      expect(tight.suggested, ChoiceKind.payoff);
      expect(tight.why, contains('não cobre as parcelas mínimas'));
    });

    test('sem dívidas não há escolha; o que não cabe na sobra aparece', () {
      expect(goalDecision(goal: goal(), saved: 0, amount: 50000, debts: const [], budget: budget, method: Method.snow, otherGoalsMonthly: 0), isNull);
      final d = goalDecision(goal: goal(), saved: 0, amount: 50000, debts: [card], budget: budget, method: Method.snow, otherGoalsMonthly: 80000)!;
      expect(d.room, 30000);
      expect(d.fits, isFalse);
    });
  });

  group('aplicar, avisos e dados', () {
    test('aplicar a escolha muda a contribuição e soma a parte das dívidas ao plano; não mexe no guardado', () async {
      final st = AppState(store: MemoryStore(), clock: () => now);
      await st.startDemo();
      final trip = st.goals.firstWhere((g) => g.name == 'Viagem');
      final before = st.saved(trip.id), plan = st.budget.plan, movesBefore = st.savingsMoves.length;
      final d = st.decisionFor(trip, 20000)!;
      await st.applyGoalChoice(trip, d.of(ChoiceKind.split));
      expect(trip.monthly, 10000);
      expect(st.budget.plan, plan + 10000);
      expect(st.saved(trip.id), before);
      expect(st.savingsMoves.length, movesBefore);
      await st.useGoalsInBudget();
      expect(st.budget.reserve, st.plannedMonthly());
    });

    test('meta fora do prazo vira aviso informativo; prioridade baixa não avisa; a assinatura muda com o plano', () {
      final g = goal(deadline: '2027-09', monthly: 25000);
      final a = goalAlerts([g], (_) => 0, now).single;
      expect(a.level, AlertLevel.info);
      expect(a.group, AlertGroup.goals);
      expect(a.action, 'goal:7');
      expect(goalAlerts([goal(deadline: '2027-09', monthly: 25000, priority: 2)], (_) => 0, now), isEmpty);
      expect(goalAlerts([goal(deadline: '2027-09', monthly: 50000)], (_) => 0, now), isEmpty);
      expect(goalAlerts([goal(deadline: '2027-09', monthly: 30000)], (_) => 0, now).single.signature, isNot(a.signature));
    });

    test('prazo, prioridade, plano e banco sobrevivem ao salvar, abrir, copiar e puxar da conta', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.startOwn(name: 'Ana', budget: Budget(income: 300000, expenses: 200000));
      await st.addGoal(name: 'Curso', kind: GoalKind.goal, target: 300000, icon: 'curso', deadline: '2027-06', priority: 0, monthly: 40000, bank: '  Banco X  ');
      final again = AppState(store: store, clock: () => now);
      await again.load();
      final g = again.goals.single;
      expect([g.deadline, g.priority, g.monthly, g.bank, g.icon], ['2027-06', 0, 40000, 'Banco X', 'curso']);
      // O servidor só guarda nome, tipo e meta: o resto fica pelo aparelho.
      final remote = <String, dynamic>{
        'format': 'quita-conta-v1',
        'savingsGoals': [
          {'id': 'r1', 'import_key': goalKey(again, g), 'name': 'Curso', 'kind': 'objetivo', 'target_cents': 300000, 'created_at': '2026-11-01'},
        ],
      };
      final local = exportToLocalJson(remote, again);
      expect(local, contains('"deadline":"2027-06"'));
      expect(local, contains('"bank":"Banco X"'));
      expect(local, contains('"monthly":40000'));
    });

    test('cópia antiga sem os campos novos abre com prioridade média e sem prazo', () {
      final g = SavingsGoal.fromJson({'id': 1, 'name': 'A', 'kind': 'goal', 'target': 1000, 'icon': 'guardar', 'createdAt': '2026-01-01'});
      expect([g.deadline, g.priority, g.monthly, g.bank], [null, 1, 0, null]);
    });
  });
}
