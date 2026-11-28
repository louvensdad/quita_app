import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quita/core/money.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/calendar.dart';
import 'package:quita/domain/decisions.dart';
import 'package:quita/domain/engine.dart';
import 'package:quita/domain/savings.dart';

final now = DateTime(2026, 11, 27, 10);

Future<AppState> demo() async {
  final st = AppState(store: MemoryStore(), clock: () => now);
  await st.startDemo();
  return st;
}

void main() {
  group('guardar', () {
    test('projeção: sem taxa soma os aportes; com taxa rende sobre o saldo', () {
      expect(project(100000, 20000, 0, 3), [100000, 120000, 140000, 160000]);
      final p = project(100000, 0, 1, 2);
      expect(p, [100000, 101000, 102010]);
      expect(project(0, 10000, 50, 1).last, 10000 + 0, reason: 'taxa acima de 20% ao mês é limitada; sem saldo não rende');
    });

    test('meses até a meta contam só aportes', () {
      expect(monthsToTarget(125000, 300000, 20000), 9); // 175000 / 20000 = 8,75
      expect(monthsToTarget(300000, 300000, 0), 0);
      expect(monthsToTarget(0, 300000, 0), isNull);
      expect(monthsToTarget(0, 0, 100), isNull);
    });

    test('reserva sugerida é de 3 a 6 meses do essencial', () {
      final r = reserveRange(230000);
      expect((r.min, r.max), (690000, 1380000));
    });

    test('retirada acima do registrado é recusada; desfazer cria reversão', () async {
      final st = await demo();
      final g = st.goals.firstWhere((g) => g.name == 'Viagem');
      expect(st.saved(g.id), 80000);
      expect(await st.moveSavings(g, -90000, st.today), contains('Não dá para retirar'));
      expect(await st.moveSavings(g, 30000, st.today), isNull);
      expect(st.saved(g.id), 110000);
      final m = st.savingsMoves.last;
      expect(await st.undoSavings(m), isNull);
      expect(st.saved(g.id), 80000);
      expect(m.reversed, isTrue);
      expect(st.savingsMoves.last.reverses, m.id);
    });

    test('desfazer um depósito já retirado é recusado para não ficar negativo', () async {
      final st = await demo();
      final g = await st.addGoal(name: 'Curso', kind: GoalKind.goal, target: 0, icon: 'curso');
      await st.moveSavings(g, 10000, st.today);
      final dep = st.savingsMoves.last;
      await st.moveSavings(g, -10000, st.today);
      expect(await st.undoSavings(dep), contains('negativa'));
      expect(st.saved(g.id), 0);
    });

    test('excluir caixinha apaga só os registros dela', () async {
      final st = await demo();
      final car = st.goals.firstWhere((g) => g.name == 'Carro');
      final before = st.savingsMoves.length;
      await st.deleteGoal(car);
      expect(st.goalById(car.id), isNull);
      expect(st.savingsMoves.length, before - 1);
    });
  });

  group('calendário', () {
    test('novembro de 2026 começa no domingo e marca vencimentos e recebimento', () async {
      final st = await demo();
      final cal = monthCalendar(st.debts, st.budget, st.history, 2026, 11);
      expect(cal.firstWeekday, 0);
      expect(cal.daysInMonth, 30);
      expect(cal.on(5).single.kind, CalKind.income);
      expect(cal.on(10).single.name, 'Financiamento Caixa');
      expect(cal.weeks, [0, 35000, 0, 18000 + 22000 + 20000, 0]);
      expect(cal.heaviest, 3);
    });

    test('vencimento 31 vai para o último dia de fevereiro; pagamento revertido some', () async {
      final st = await demo();
      final d = st.debts.first..dueDay = 31;
      await st.registerPayment(d, 1000, '2027-02-03');
      await st.registerPayment(d, 2000, '2027-02-04');
      await st.undo(st.history.last);
      final cal = monthCalendar(st.debts, st.budget, st.history, 2027, 2);
      expect(cal.on(28).where((i) => i.kind == CalKind.due).map((i) => i.debtId), contains(d.id));
      expect(cal.on(3).single.kind, CalKind.paid);
      expect(cal.on(4), isEmpty);
      expect(monthCalendar(st.debts, st.budget, st.history, 2028, 2).on(29).where((i) => i.debtId == d.id), isNotEmpty);
    });
  });

  group('simular', () {
    test('atalhos viram ajustes do motor e mudam o prazo sem tocar nos registros', () async {
      final st = await demo();
      final base = st.currentScenario;
      final sc = base.copy();
      applyPreset(sc, LabPreset.gig);
      applyPreset(sc, LabPreset.incomeDrop);
      expect(sc.adjustments.map((a) => (a.from, a.to, a.amount)), [(1, 3, 20000), (2, 3, -50000)]);
      applyPreset(sc, LabPreset.extraPayment);
      expect(sc.extra, 50000);
      final r = sc.run(st.engineDebts);
      final r0 = base.run(st.engineDebts);
      expect(r.ok && r0.ok, isTrue);
      expect(r.months, lessThanOrEqualTo(r0.months));
      expect(st.totalOpen, 1218000);
      expect(st.history, isEmpty);
    });

    test('aplicar muda só valor mensal e estratégia; cenários limitados a 20', () async {
      final st = await demo();
      final sc = st.currentScenario.copy()
        ..monthly = 160000
        ..method = Method.avalanche
        ..extra = 99999;
      await st.applyScenario(sc);
      expect(st.budget.plan, 160000);
      expect(st.method, Method.avalanche);
      expect(st.totalOpen, 1218000);
      for (var i = 0; i < 20; i++) {
        expect(await st.saveScenario(sc, 'C$i'), isNull);
      }
      expect(await st.saveScenario(sc, 'demais'), contains('Limite'));
      expect(st.scenarios.first.name, 'C19');
    });
  });

  group('negociar', () {
    test('parcela que não cabe no orçamento é sinalizada; juros implícitos calculados', () async {
      final st = await demo();
      final nubank = st.debts.first; // 1240, parcela 180
      // disponível 1650; outras parcelas 220 + 350 + 200 = 770; sobra 880
      final ok = evaluateNegotiation(nubank, st.debts, st.budget, st.method, cash: 100000, parcel: 10000, installments: 12)!;
      expect(ok.room, 88000);
      expect(ok.parcelFits, isTrue);
      expect(ok.installmentTotal, 120000);
      expect(ok.discount!, closeTo(19.35, .01));
      expect(ok.monthlyRate!, greaterThan(2.9));
      final bad = evaluateNegotiation(nubank, st.debts, st.budget, st.method, parcel: 90000, installments: 2)!;
      expect(bad.parcelFits, isFalse);
      expect(evaluateNegotiation(nubank, st.debts, st.budget, st.method), isNull);
    });

    test('mensagem traz os valores e nenhuma promessa de envio', () {
      final m = negotiationMessage('PicPay', cash: 150000, entry: 10000, parcel: 20000, installments: 10, money: brl);
      expect(m, contains(r'à vista de R$ 1.500,00'));
      expect(m, contains(r'R$ 100,00 de entrada mais 10 parcelas de R$ 200,00'));
      expect(m, contains('comprovante de quitação'));
    });

    test('proposta fica só no histórico', () async {
      final st = await demo();
      await st.addProposal(Proposal(id: 0, debtId: 2, debtName: 'PicPay', date: '', cash: 150000));
      expect(st.proposals.single.date, '2026-11-27');
      expect(st.debtById(2)!.balance, 238000);
    });
  });

  group('cópia dos dados', () {
    test('exportar e restaurar mantém tudo e aponta duplicadas', () async {
      final a = await demo();
      await a.saveScenario(a.currentScenario, 'X');
      final json = a.exportJson();
      final b = AppState(store: MemoryStore(), clock: () => now);
      await b.load();
      await b.addDebt(name: 'picpay ', balance: 100, minimum: 10);
      final p = b.previewImport(json)!;
      expect(p.debts, 4);
      expect(p.goals, 3);
      expect(p.duplicates, ['PicPay']);
      await b.applyImport(p);
      expect(b.debts.length, 4);
      expect(b.savedTotal, a.savedTotal);
      expect(b.scenarios.single.name, 'X');
      final g = await b.addGoal(name: 'Nova', kind: GoalKind.goal, target: 0, icon: 'guardar');
      expect(a.goals.map((x) => x.id), isNot(contains(g.id)), reason: 'ids novos não colidem com os importados');
    });

    test('texto inválido não é aceito; arquivo da fase 1 ainda carrega', () async {
      final st = AppState(store: MemoryStore(), clock: () => now);
      expect(st.previewImport('oi'), isNull);
      expect(st.previewImport('{"a":1}'), isNull);
      final old = MemoryStore()
        ..data = jsonEncode({
          'version': 1, 'onboarded': true, 'demo': false, 'name': '', 'theme': 'system', 'privacy': false, 'method': 'snow',
          'budget': {'income': 300000, 'expenses': 100000, 'reserve': 0, 'plan': 50000, 'incomeDay': null}, 'debts': [], 'history': [], 'seq': 3,
        });
      final v1 = AppState(store: old, clock: () => now);
      await v1.load();
      expect(v1.onboarded, isTrue);
      expect(v1.goals, isEmpty);
      expect(v1.budget.income, 300000);
    });
  });
}
