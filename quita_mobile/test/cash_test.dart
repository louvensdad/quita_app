import 'package:flutter_test/flutter_test.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/cash.dart';
import 'package:quita/domain/ledger.dart';
import 'package:quita/domain/model.dart';

final now = DateTime(2026, 11, 27, 10); // sexta-feira
const t0 = '2026-11-27T08:00:00.000';
const after = '2026-11-27T09:00:00.000';

Entry e(int id, EntryKind k, int amount, {PayMethod m = PayMethod.debit, String created = after, String date = '2026-11-27', String? cat, int? rec}) => Entry(
    id: id, kind: k, amount: amount, date: date, description: '', method: m, splits: cat == null ? const [] : [Split(cat, amount)], recurringId: rec, createdAt: created);

Recurring rec(int id, EntryKind k, int amount, int day, {Freq f = Freq.monthly, int? day2, String? date, String d = 'x'}) =>
    Recurring(id: id, kind: k, description: d, categoryId: k == EntryKind.income ? 'salario' : 'moradia', amount: amount, day: day, freq: f, day2: day2, date: date);

CashOutlook look(Ledger l, {List<Debt> debts = const [], List<Movement> h = const [], Budget? b, int saved = 0, int balance = 200000}) =>
    outlook(l: l, accounts: [CashAccount(id: 1, name: 'Conta', kind: AccountKind.checking, balance: balance, updatedAt: t0)], debts: debts, debtHistory: h, budget: b ?? Budget(), reserveSavedThisMonth: saved, now: now);

void main() {
  group('saldo conhecido', () {
    test('lançamentos depois do saldo informado ajustam a estimativa; crédito e transferência não', () {
      final l = Ledger(entries: [
        e(1, EntryKind.expense, 10000),
        e(2, EntryKind.expense, 5000, m: PayMethod.credit),
        e(3, EntryKind.cardPayment, 30000),
        e(4, EntryKind.income, 50000),
        e(5, EntryKind.transfer, 70000),
        e(6, EntryKind.expense, 99900, created: '2026-11-26T10:00:00'),
      ]);
      final h = [Movement(id: 1, debtId: 1, debtName: 'Cartão', kind: MoveKind.payment, amount: 20000, date: '2026-11-27', createdAt: after)];
      final o = look(l, h: h);
      expect(o.informed, 200000);
      expect(o.known, 200000 - 10000 - 30000 + 50000 - 20000);
      expect(o.estimated, isTrue);
    });

    test('confirmar agora uma conta paga antes do saldo informado não desconta de novo, e sai do comprometido', () {
      final rent = rec(2, EntryKind.expense, 120000, 10, d: 'Aluguel');
      final l = Ledger(recurring: [rent]);
      final before = look(l);
      expect(before.commitments.single.overdue, isTrue);
      l.entries.add(e(1, EntryKind.expense, 120000, date: '2026-11-10', cat: 'moradia', rec: 2, m: PayMethod.boleto));
      final after = look(l);
      expect(after.known, 200000, reason: 'o pagamento de 10/11 já estava no saldo informado em 27/11');
      expect(after.commitments, isEmpty);
      expect(after.available, before.available + 120000);
    });

    test('conta fora do disponível (reserva) não entra, mas aparece à parte', () {
      final o = outlook(
          l: Ledger(),
          accounts: [
            CashAccount(id: 1, name: 'Corrente', kind: AccountKind.checking, balance: 100000, updatedAt: t0),
            CashAccount(id: 2, name: 'Reserva', kind: AccountKind.savings, balance: 500000, updatedAt: t0, counts: false),
          ],
          debts: const [], debtHistory: const [], budget: Budget(), reserveSavedThisMonth: 0, now: now);
      expect((o.known, o.excluded, o.accounts), (100000, 500000, 1));
    });

    test('sem contas informadas não há saldo', () {
      final o = outlook(l: Ledger(), accounts: const [], debts: const [], debtHistory: const [], budget: Budget(), reserveSavedThisMonth: 0, now: now);
      expect(o.hasBalance, isFalse);
    });
  });

  group('frequências', () {
    test('quinzenal, semanal e uma vez', () {
      expect(occurrencesIn(rec(1, EntryKind.income, 1, 20, f: Freq.biweekly, day2: 5), '2026-11').map((d) => d.day), [5, 20]);
      expect(occurrencesIn(rec(1, EntryKind.income, 1, 31, f: Freq.biweekly, day2: 15), '2027-02').map((d) => d.day), [15, 28]);
      expect(occurrencesIn(rec(1, EntryKind.income, 1, 5, f: Freq.weekly), '2026-11').map((d) => d.day), [6, 13, 20, 27], reason: 'sextas de novembro');
      expect(occurrencesIn(rec(1, EntryKind.expense, 1, 0, f: Freq.once, date: '2026-12-02'), '2026-12').map((d) => d.day), [2]);
      expect(occurrencesIn(rec(1, EntryKind.expense, 1, 0, f: Freq.once, date: '2026-12-02'), '2026-11'), isEmpty);
    });

    test('confirmações cobrem as datas em ordem; uma vez fica confirmado de vez', () {
      final weekly = rec(1, EntryKind.income, 30000, 5, f: Freq.weekly);
      final bill = rec(2, EntryKind.expense, 18000, 0, f: Freq.once, date: '2026-11-15');
      final l = Ledger(recurring: [weekly, bill], entries: [e(1, EntryKind.income, 30000, rec: 1, date: '2026-11-06', cat: 'salario'), e(2, EntryKind.income, 30000, rec: 1, date: '2026-11-13', cat: 'salario')]);
      expect(pendingIn(l, '2026-11').map((o) => (o.recurring.id, o.date.day)), [(2, 15), (1, 20), (1, 27)]);
      l.entries.add(e(3, EntryKind.expense, 18000, rec: 2, date: '2026-11-16', cat: 'moradia'));
      expect(pendingIn(l, '2026-11').map((o) => o.recurring.id), [1, 1]);
      expect(summarize(l, const [], '2026-11').pendingIncome, 60000);
    });
  });

  group('próximo recebimento', () {
    test('salário do mês já confirmado: o próximo é o do mês seguinte', () {
      final l = Ledger(recurring: [rec(1, EntryKind.income, 300000, 5)], entries: [e(1, EntryKind.income, 300000, rec: 1, date: '2026-11-05', cat: 'salario')]);
      expect(nextIncome(l, Budget(), now)!.date, DateTime(2026, 12, 5));
    });

    test('semanal: hoje mesmo, se ainda não confirmado', () {
      final l = Ledger(recurring: [rec(1, EntryKind.income, 30000, 5, f: Freq.weekly)]);
      expect(nextIncome(l, Budget(), now)!.date, DateTime(2026, 11, 27));
    });

    test('sem recorrente de receita usa o dia do orçamento; renda variável sem previsão não tem data', () {
      expect(nextIncome(Ledger(), Budget(income: 300000, incomeDay: 5), now)!.date, DateTime(2026, 12, 5));
      expect(nextIncome(Ledger(), Budget(), now), isNull);
      expect(look(Ledger()).until, DateTime(2026, 12, 1), reason: 'sem previsão, a janela vai até o fim do mês');
    });
  });

  group('comprometido até o próximo recebimento', () {
    final salary = rec(1, EntryKind.income, 300000, 5, d: 'Salário');
    Ledger base() => Ledger(recurring: [salary], entries: [e(1, EntryKind.income, 300000, rec: 1, date: '2026-11-05', created: '2026-11-05T09:00:00', cat: 'salario')]);

    test('contas vencidas sem confirmação, as que vêm antes do salário e não as depois', () {
      final l = base()
        ..recurring.addAll([
          rec(2, EntryKind.expense, 120000, 10, d: 'Aluguel'),
          rec(3, EntryKind.expense, 18000, 0, f: Freq.once, date: '2026-12-02', d: 'Luz'),
          rec(4, EntryKind.expense, 9000, 0, f: Freq.once, date: '2026-12-10', d: 'Depois'),
        ]);
      final o = look(l);
      expect(o.until, DateTime(2026, 12, 5));
      expect(o.commitments.map((c) => (c.label, c.amount, c.overdue)), [('Aluguel', 120000, true), ('Luz', 18000, false)]);
    });

    test('parcelas: atrasada, por vencer no mês, a do mês seguinte dentro da janela; paga não entra', () {
      Debt debt(int id, int day, {int min = 20000}) => Debt(id: id, name: 'D$day', balance: 500000, minimum: min, dueDay: day, createdAt: '2026-01-01');
      final debts = [debt(1, 22), debt(2, 30), debt(3, 3), debt(4, 25)];
      final h = [Movement(id: 1, debtId: 4, debtName: 'D25', kind: MoveKind.payment, amount: 20000, date: '2026-11-25', createdAt: '2026-11-25T10:00:00')];
      final o = look(base(), debts: debts, h: h);
      expect(o.commitments.map((c) => (c.label, c.date!.day, c.overdue)), [('D3', 3, true), ('D22', 22, true), ('D30', 30, false), ('D3', 3, false)]);
    });

    test('reserva planejada menos o que já foi guardado; dia a dia pelo que resta dos limites', () {
      final l = base()
        ..limits['alimentacao'] = 60000
        ..entries.add(e(9, EntryKind.expense, 54500, cat: 'alimentacao', created: t0));
      final o = look(l, b: Budget(reserve: 25000), saved: 10000);
      final every = o.commitments.firstWhere((c) => c.kind == CommitKind.everyday);
      expect(o.commitments.firstWhere((c) => c.kind == CommitKind.reserve).amount, 15000);
      expect(every.amount, 5500 + 8000, reason: '55 que restam em novembro + 600 × 4 dias de dezembro / 30');
      expect(o.everydayFromLimits, isTrue);
      expect(o.available, 200000 - 15000 - 13500);
      expect(o.days, 8);
      expect(o.perDay, (200000 - 28500) ~/ 8);
    });

    test('sem limites, média dos meses anteriores; sem histórico, desconhecido', () {
      final l = base()
        ..entries.addAll([
          e(7, EntryKind.expense, 60000, date: '2026-10-10', cat: 'alimentacao', created: t0),
          e(8, EntryKind.expense, 30000, date: '2026-09-10', cat: 'alimentacao', created: t0),
          e(9, EntryKind.expense, 99999, date: '2026-10-11', cat: 'moradia', created: t0, rec: 99),
        ]);
      final every = everydayUntil(l, const [], now, DateTime(2026, 12, 5));
      expect(every.amount, (45000 / 30 * 8).round());
      expect(everydayUntil(base(), const [], now, DateTime(2026, 12, 5)).unknown, isTrue);
    });
  });

  group('e se eu gastar?', () {
    test('cabe: mostra o que sobra; não cabe: sai do dia a dia, depois da reserva, depois das contas', () {
      final l = Ledger(recurring: [rec(2, EntryKind.expense, 50000, 30, d: 'Aluguel')])..limits['lazer'] = 30000;
      final o = look(l, b: Budget(reserve: 20000), balance: 120000);
      // comprometido: aluguel 50000, reserva 20000, dia a dia (lazer 30000 restante, janela até o fim do mês) 30000
      expect(o.available, 20000);
      expect(checkSpend(o, 15000).left, 5000);
      final c = checkSpend(o, 80000);
      expect(c.fits, isFalse);
      expect(c.takenFrom, [('Gastos do dia a dia (o que resta dos limites)', 30000), ('Reserva planejada do mês', 20000), ('Aluguel', 10000)]);
      expect(checkSpend(o, 200000).takenFrom.last, ('Além de tudo o que está nas contas', 80000), reason: 'faltam 180000: 100000 saem dos compromissos e 80000 nem existem');
    });
  });

  group('estado do app', () {
    test('atualizar o saldo zera o ajuste dos lançamentos anteriores', () async {
      var clock = DateTime(2026, 11, 27, 9);
      final st = AppState(store: MemoryStore(), clock: () => clock);
      await st.load();
      await st.startOwn(name: 'Ana', budget: Budget());
      final a = await st.addAccount(name: 'Corrente', kind: AccountKind.checking, balance: 100000);
      clock = DateTime(2026, 11, 27, 10);
      await st.addEntry(kind: EntryKind.expense, amount: 20000, date: '2026-11-27', splits: [const Split('lazer', 20000)]);
      expect(st.cashOutlook.known, 80000);
      clock = DateTime(2026, 11, 27, 11);
      await st.updateAccount(a, name: 'Corrente', kind: AccountKind.checking, balance: 79000, counts: true);
      expect(st.cashOutlook.known, 79000);
    });

    test('contas sobrevivem a salvar e carregar e a trazer da conta', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.startDemo();
      final again = AppState(store: store, clock: () => now);
      await again.load();
      expect(again.accounts.map((a) => a.name), st.accounts.map((a) => a.name));
      expect(again.cashOutlook.available, st.cashOutlook.available);
    });

    test('exemplo: disponível até o próximo salário bate com a soma das partes', () async {
      final st = AppState(store: MemoryStore(), clock: () => now);
      await st.startDemo();
      final o = st.cashOutlook;
      expect(o.next!.date, DateTime(2026, 12, 5));
      expect(o.available, o.known - o.commitments.fold(0, (a, c) => a + c.amount));
      expect(o.commitments.any((c) => c.label == 'Aluguel' && c.overdue), isTrue);
    });
  });
}
