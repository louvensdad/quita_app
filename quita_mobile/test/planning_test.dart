import 'package:flutter_test/flutter_test.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/cash.dart';
import 'package:quita/domain/decisions.dart';
import 'package:quita/domain/engine.dart';
import 'package:quita/domain/ledger.dart';
import 'package:quita/domain/model.dart';
import 'package:quita/domain/planning.dart';
import 'package:quita/domain/savings.dart';

final now = DateTime(2026, 11, 20, 10);

Debt debt(int id, String name, int balance, {double? rate, int minimum = 10000, int? dueDay, bool essential = false}) =>
    Debt(id: id, name: name, balance: balance, rate: rate, minimum: minimum, dueDay: dueDay, essential: essential, createdAt: '2026-01-01');

CashOutlook noCash(Ledger l, Budget b) => outlook(l: l, accounts: const [], debts: const [], debtHistory: const [], budget: b, reserveSavedThisMonth: 0, now: now);

PlanInputs inputs({Ledger? l, Budget? b, List<Debt> debts = const [], List<Movement> history = const [], List<Proposal> proposals = const [], List<SavingsGoal> goals = const [], Map<int, int> saved = const {}, List<SavingsMove> moves = const [], List<CashAccount> accounts = const [], Method method = Method.smart}) {
  final led = l ?? Ledger();
  final bud = b ?? Budget(income: 300000, expenses: 150000, plan: 60000);
  final ranks = smartRank(debts: debts, history: history, proposals: proposals, budget: bud, now: now);
  return PlanInputs(
    l: led, history: history, budget: bud, debts: debts, engine: [for (final d in debts) d.toEngine(tier: ranks[d.id]?.tier ?? 5)], method: method,
    goals: goals, savedOf: (id) => saved[id] ?? 0, moves: moves,
    cash: outlook(l: led, accounts: accounts, debts: debts, debtHistory: history, budget: bud, reserveSavedThisMonth: 0, now: now), now: now,
  );
}

void main() {
  group('estratégia inteligente', () {
    test('atrasada, depois desconto, vitória rápida e juros altos; essencial antes de tudo; cada uma com motivo', () {
      final debts = [
        debt(1, 'Empréstimo', 900000, rate: 3, minimum: 30000),
        debt(2, 'Cartão', 400000, rate: 12, minimum: 20000),
        debt(3, 'Boleto atrasado', 300000, rate: 2, minimum: 15000, dueDay: 10),
        debt(4, 'Loja', 50000, rate: 4, minimum: 5000),
        debt(5, 'Caixa', 600000, rate: 1.5, minimum: 20000),
        debt(6, 'Conta de luz', 80000, rate: 1, minimum: 10000, essential: true),
        debt(7, 'Amigo', 250000, minimum: 0),
      ];
      final proposals = [Proposal(id: 1, debtId: 5, debtName: 'Caixa', date: '2026-11-01', cash: 300000)];
      final b = Budget(income: 500000, expenses: 200000, plan: 150000);
      final ranks = smartRank(debts: debts, history: const [], proposals: proposals, budget: b, now: now);
      expect(ranks[3]!.tier, 5, reason: 'atrasada, mas a 2%: a parcela já vem antes; o extra segue os juros');
      expect(ranks[3]!.why, startsWith('Está atrasada'));
      expect(ranks[2]!.tier, 1, reason: '12% de R\$ 4.000 = R\$ 480 de juros, parcela de R\$ 200');
      expect(ranks[2]!.why, contains('não cobre os juros do mês (R\$ 480,00)'));
      expect(ranks[5]!.tier, 2);
      expect(ranks[5]!.why, contains('50% de desconto'));
      expect(ranks[4]!.tier, 3, reason: 'R\$ 500 cabe em 2 meses da sobra de R\$ 500');
      expect(ranks[4]!.why, contains('libera R\$ 50,00'));
      expect(ranks[1]!.tier, 5);
      expect(ranks[7]!.tier, 6);
      final eng = [for (final d in debts) d.toEngine(tier: ranks[d.id]!.tier)];
      expect(order(eng, Method.smart).map((d) => d.id), [6, 2, 5, 4, 1, 3, 7]);
      expect(orderReason(debts[5], Method.smart, ranks), contains('essencial'));
      expect(orderReason(debts[0], Method.avalanche, ranks), contains('Juros de 3% ao mês'));
      expect(orderReason(debts[3], Method.snow, ranks), contains('Saldo de R\$ 500,00'));
      final smart = simulate(eng, 150000, Method.smart);
      expect(smart.ok, isTrue, reason: 'sem a regra do saldo que cresce, o cartão a 12% crescia sem fim');
      expect(smart.months, lessThan(simulate(eng, 150000, Method.snow).months));
      expect(smart.interest, lessThan(simulate(eng, 150000, Method.snow).interest));
    });

    test('desconto antigo ou pequeno não conta; sem sobra no plano não há vitória rápida', () {
      final d = debt(1, 'Caixa', 600000, rate: 1.5, minimum: 20000);
      final old = Proposal(id: 1, debtId: 1, debtName: 'Caixa', date: '2026-05-01', cash: 200000);
      final small = Proposal(id: 2, debtId: 1, debtName: 'Caixa', date: '2026-11-01', cash: 500000);
      expect(smartRank(debts: [d], history: const [], proposals: [old, small], budget: Budget(plan: 20000), now: now)[1]!.tier, 5);
      final tiny = debt(2, 'Loja', 10000, rate: 1, minimum: 10000);
      expect(smartRank(debts: [tiny], history: const [], proposals: const [], budget: Budget(plan: 10000), now: now)[2]!.tier, 5);
    });

    test('estratégia escolhida no app persiste e sobrevive a trazer da conta', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.startDemo();
      await st.setMethod(Method.smart);
      final again = AppState(store: store, clock: () => now);
      await again.load();
      expect(again.method, Method.smart);
      expect(again.sim.ok, isTrue);
      // Visto no emulador: quitar primeiro as atrasadas deixava a inteligente R$ 619 mais cara nos exemplos.
      expect(again.simFor(Method.smart).interest, lessThanOrEqualTo(again.simFor(Method.avalanche).interest));
    });
  });

  group('replanejamento', () {
    final debts = [debt(1, 'Cartão', 300000, rate: 8, minimum: 20000)];

    test('renda menor: o plano deixa de caber, mostra antes e depois e sugere o disponível', () {
      final p = inputs(debts: debts);
      final before = Budget(income: 300000, expenses: 150000, plan: 60000);
      final after = Budget(income: 200000, expenses: 150000, plan: 60000);
      final r = compareBudgets(p, before, after);
      expect(r.lines.first.before, 'R\$ 1.500,00');
      expect(r.lines.first.after, 'R\$ 500,00');
      expect(r.lines.first.worse, isTrue);
      expect(r.suggestedPlan, 50000);
      expect(r.suggestedWhy, contains('passa do disponível'));
      expect(r.lines.any((x) => x.label == 'Dívidas quitadas em'), isTrue);
    });

    test('renda maior: sugere somar a diferença ao plano; quita antes e paga menos juros', () {
      final p = inputs(debts: debts);
      final before = Budget(income: 300000, expenses: 150000, plan: 60000);
      final after = Budget(income: 330000, expenses: 150000, plan: 60000);
      final r = compareBudgets(p, before, after);
      expect(r.suggestedPlan, 90000);
      expect(p.simWith(90000).months, lessThan(p.simWith(60000).months));
      expect(r.suggestedWhy, contains('Sobram R\$ 300,00 a mais'));
    });

    test('parcelas que não cabem e metas que deixam de caber viram aviso; sem dívidas, sem sugestão de plano', () {
      final g = SavingsGoal(id: 9, name: 'Viagem', kind: GoalKind.goal, target: 100000, icon: 'viagem', createdAt: '2026-11-01', monthly: 30000);
      final p = inputs(debts: debts, goals: [g]);
      final r = compareBudgets(p, Budget(income: 300000, expenses: 150000, plan: 60000), Budget(income: 160000, expenses: 150000, plan: 60000));
      expect(r.notes.first, contains('parcelas mínimas'));
      expect(r.notes.last, contains('As metas planejam R\$ 300,00'));
      expect(r.lines.last.after, startsWith('faltam'));
      final none = compareBudgets(inputs(), Budget(income: 300000, expenses: 150000), Budget(income: 400000, expenses: 150000));
      expect(none.suggestedPlan, isNull);
      expect(none.lines.length, 2);
    });
  });

  group('plano do salário', () {
    Ledger salaryLedger() => Ledger(
          recurring: [
            Recurring(id: 1, kind: EntryKind.income, description: 'Salário', categoryId: 'salario', amount: 300000, day: 5),
            Recurring(id: 2, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 10),
            Recurring(id: 3, kind: EntryKind.expense, description: 'Internet', categoryId: 'moradia', amount: 30000, day: 15),
          ],
          limits: {'alimentacao': 50000, 'transporte': 15000},
        );

    test('exemplo do documento: R\$ 3.000 em fixas 1.500, variáveis 650, dívidas 400, reserva 100 e livre 350', () {
      final p = inputs(l: salaryLedger(), b: Budget(income: 300000, expenses: 150000, reserve: 10000, plan: 40000), debts: [debt(1, 'Cartão', 500000, rate: 5, minimum: 40000)]);
      final s = salaryPlan(p, '2026-12');
      final v = {for (final x in s.lines) x.kind: x.planned};
      expect(s.expected, 300000);
      expect(v, {SalaryKind.fixed: 150000, SalaryKind.debts: 40000, SalaryKind.variable: 65000, SalaryKind.goals: 10000, SalaryKind.free: 35000});
      expect(s.shortfall, 0);
    });

    test('recebeu menos: corta livre, extra, metas e dia a dia, nunca fixas e parcelas', () {
      final l = salaryLedger();
      l.entries.add(Entry(id: 10, kind: EntryKind.income, amount: 250000, date: '2026-11-05', description: 'Salário', splits: const [Split('salario', 250000)], recurringId: 1, createdAt: 'x'));
      final p = inputs(l: l, b: Budget(income: 300000, expenses: 150000, reserve: 10000, plan: 40000), debts: [debt(1, 'Cartão', 500000, rate: 5, minimum: 40000)]);
      final s = salaryPlan(p, '2026-11');
      expect(s.received, 250000);
      expect(s.difference, -50000);
      final a = {for (final x in s.lines) x.kind: x.adjusted};
      expect(a[SalaryKind.free], 0);
      expect(a[SalaryKind.goals], 0);
      expect(a[SalaryKind.variable], 60000, reason: 'faltam 150: reserva 100 sai inteira, 50 saem do dia a dia');
      expect(a[SalaryKind.fixed], 150000);
      expect(a[SalaryKind.debts], 40000);
      final worse = salaryPlan(inputs(l: Ledger(recurring: l.recurring, entries: [Entry(id: 11, kind: EntryKind.income, amount: 150000, date: '2026-11-05', description: 'Salário', splits: const [Split('salario', 150000)], recurringId: 1, createdAt: 'x')], limits: l.limits),
          b: Budget(income: 300000, expenses: 150000, reserve: 10000, plan: 40000), debts: [debt(1, 'Cartão', 500000, rate: 5, minimum: 40000)]), '2026-11');
      expect(worse.shortfall, 40000, reason: 'fixas 1.500 + dívidas 400 passam do recebido 1.500');
    });

    test('renda semanal: conta os recebimentos do mês e quanto separar de cada um', () {
      final l = Ledger(recurring: [
        Recurring(id: 1, kind: EntryKind.income, description: 'Corridas', categoryId: 'renda-extra', amount: 80000, day: 5, freq: Freq.weekly),
        Recurring(id: 2, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 100000, day: 10),
      ]);
      final s = salaryPlan(inputs(l: l, b: Budget()), '2027-01');
      expect(s.receipts, 5, reason: 'janeiro de 2027 tem 5 sextas');
      expect(s.expected, 400000);
      expect(s.perReceiptFixed, 20000);
    });
  });

  group('previsão', () {
    test('7 dias: saldo real, contas previstas, parcela confirmada, dia a dia estimado e o dia em que falta', () {
      final l = Ledger(recurring: [
        Recurring(id: 1, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 22),
        Recurring(id: 2, kind: EntryKind.income, description: 'Salário', categoryId: 'salario', amount: 300000, day: 5),
      ], limits: {'alimentacao': 30000});
      final p = inputs(l: l, b: Budget(income: 300000), debts: [debt(1, 'Cartão', 300000, rate: 8, minimum: 20000, dueDay: 25)], accounts: [CashAccount(id: 1, name: 'C', kind: AccountKind.checking, balance: 100000, updatedAt: '2026-11-20T09:00:00')]);
      final f = windowForecast(p, 7);
      expect(f.start, 100000);
      expect(f.items.map((i) => (i.label, i.c)), containsAll([('Aluguel', Certainty.planned), ('Parcela: Cartão', Certainty.confirmed)]));
      expect(f.items.any((i) => i.c == Certainty.estimated), isTrue);
      expect(f.items.any((i) => i.label == 'Salário'), isFalse, reason: 'dia 5 de dezembro fica fora dos 7 dias');
      expect(f.firstShort, DateTime(2026, 11, 22));
      final m = windowForecast(p, 30);
      expect(m.items.any((i) => i.label == 'Salário' && i.amount == 300000), isTrue);
    });

    test('3 e 12 meses: dívidas caem pelo motor, quitação e meta aparecem como marcos, reserva cresce pelo planejado', () {
      final reserve = SavingsGoal(id: 9, name: 'Reserva', kind: GoalKind.reserve, target: 100000, icon: 'escudo', createdAt: '2026-11-01', monthly: 20000);
      final p = inputs(b: Budget(income: 300000, expenses: 150000, plan: 60000), debts: [debt(1, 'Cartão', 300000, rate: 8, minimum: 20000)], goals: [reserve], saved: {9: 40000});
      final m = monthsForecast(p, 12);
      expect(m.length, 12);
      expect(m.first.month, '2026-11');
      expect(m[1].debtLeft, lessThan(m[0].debtLeft));
      expect(m.expand((x) => x.events), contains('Quita Cartão'));
      expect(m[2].events, contains('Meta "Reserva" alcançada'));
      expect(m[0].reserve, 60000);
      expect(m[5].reserve, 100000, reason: 'não passa da meta');
      expect(m[0].goals, 20000);
      reserve.monthly = 0;
      final viaBudget = monthsForecast(inputs(b: Budget(income: 300000, expenses: 150000, reserve: 15000, plan: 60000), goals: [reserve], saved: {9: 40000}), 3);
      expect(viaBudget[1].reserve, 70000, reason: 'sem contribuição nas metas, a reserva do orçamento entra na projeção');
    });
  });

  group('saúde financeira', () {
    test('contas atrasadas e renda apertada: precisa de atenção, etapa de recuperação', () {
      final p = inputs(b: Budget(income: 200000, expenses: 150000, plan: 70000), debts: [debt(1, 'Cartão', 300000, rate: 8, minimum: 70000, dueDay: 10)]);
      final h = healthOf(p);
      expect(h.headline, 'Sua saúde financeira precisa de atenção.');
      expect(h.stage, Stage.recovery);
      expect(h.items.firstWhere((i) => i.title == 'Contas em dia').h, Health.problem);
      expect(h.items.firstWhere((i) => i.title == 'Despesas essenciais').h, Health.problem);
    });

    test('pagou dívidas e ficou nos limites: melhorando, como no exemplo do documento', () {
      final l = Ledger(limits: {'alimentacao': 50000}, entries: [
        for (final m in ['2026-09', '2026-10'])
          Entry(id: m.hashCode, kind: EntryKind.expense, amount: 40000, date: '$m-10', description: 'Mercado', splits: const [Split('alimentacao', 40000)], createdAt: 'x'),
      ]);
      final history = [Movement(id: 1, debtId: 1, debtName: 'Cartão', kind: MoveKind.payment, amount: 30000, date: '2026-11-05', createdAt: 'x')];
      final p = inputs(l: l, b: Budget(income: 400000, expenses: 150000, plan: 60000), debts: [debt(1, 'Cartão', 300000, rate: 8, minimum: 20000, dueDay: 25)], history: history);
      final h = healthOf(p);
      expect(h.headline, 'Sua saúde financeira está melhorando.');
      expect(h.summary, 'Você reduziu suas dívidas, manteve os gastos dentro dos limites e está com as contas em dia.');
      expect(h.stage, Stage.stability);
    });

    test('sem dívidas e reserva completa: conquista; faltando dados, diz o que falta', () {
      final reserve = SavingsGoal(id: 9, name: 'Reserva', kind: GoalKind.reserve, target: 450000, icon: 'escudo', createdAt: '2026-11-01');
      final h = healthOf(inputs(b: Budget(income: 400000, expenses: 150000), goals: [reserve], saved: {9: 450000}));
      expect(h.stage, Stage.conquest);
      final empty = healthOf(inputs(b: Budget()));
      expect(empty.items.first.h, Health.unknown);
      expect(empty.items.firstWhere((i) => i.title == 'Limites de gastos').text, contains('Defina limites'));
    });
  });
}
