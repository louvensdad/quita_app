import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/data/sync_mapping.dart';
import 'package:quita/domain/ledger.dart';
import 'package:quita/domain/model.dart';

final now = DateTime(2026, 11, 27, 10);
const nov = '2026-11';

Entry entry(int id, EntryKind k, int amount, String date, {List<Split> splits = const [], int inst = 1, String desc = ''}) =>
    Entry(id: id, kind: k, amount: amount, date: date, description: desc, splits: splits, installments: inst, createdAt: '2026-11-01T00:00:00');

Future<AppState> fresh() async {
  final st = AppState(store: MemoryStore(), clock: () => now);
  await st.load();
  await st.startOwn(name: 'Ana', budget: Budget(income: 300000, expenses: 150000));
  return st;
}

void main() {
  group('contagem sem duplicar', () {
    test('transferência entre contas próprias e pagamento de fatura não são gasto', () {
      final l = Ledger(entries: [
        entry(1, EntryKind.expense, 50000, '2026-11-03', splits: [const Split('alimentacao', 50000)]),
        entry(2, EntryKind.transfer, 50000, '2026-11-04'),
        entry(3, EntryKind.cardPayment, 80000, '2026-11-10'),
        entry(4, EntryKind.income, 300000, '2026-11-05', splits: [const Split('salario', 300000)]),
      ]);
      final s = summarize(l, const [], nov);
      expect(s.spent, 50000);
      expect(s.income, 300000);
      expect(s.transfers, 50000);
      expect(s.cardPayments, 80000);
    });

    test('compra parcelada conta uma parcela por mês; o resto da divisão vai na primeira', () {
      expect(installmentAmounts(100000, 3), [33334, 33333, 33333]);
      final l = Ledger(entries: [entry(1, EntryKind.expense, 100000, '2026-10-20', splits: [const Split('compras', 100000)], inst: 3)]);
      expect(summarize(l, const [], '2026-09').spent, 0);
      expect(summarize(l, const [], '2026-10').spent, 33334);
      expect(summarize(l, const [], nov).spent, 33333);
      expect(summarize(l, const [], '2026-12').spent, 33333);
      expect(summarize(l, const [], '2027-01').spent, 0);
    });

    test('compra parcelada dividida entre categorias soma certo em cada mês', () {
      final l = Ledger(entries: [entry(1, EntryKind.expense, 90000, '2026-11-02', splits: [const Split('compras', 60000), const Split('lazer', 30000)], inst: 2)]);
      expect(summarize(l, const [], nov).spentBy, {'compras': 30000, 'lazer': 15000});
      expect(summarize(l, const [], '2026-12').spent, 45000);
    });

    test('pagamento de dívida entra em Dívidas, lido do histórico; desfeito não conta', () {
      final h = [
        Movement(id: 1, debtId: 1, debtName: 'Cartão', kind: MoveKind.payment, amount: 20000, date: '2026-11-10', createdAt: ''),
        Movement(id: 2, debtId: 1, debtName: 'Cartão', kind: MoveKind.payment, amount: 5000, date: '2026-11-11', reversed: true, createdAt: ''),
        Movement(id: 3, debtId: 1, debtName: 'Cartão', kind: MoveKind.adjustment, amount: -3000, date: '2026-11-12', createdAt: ''),
      ];
      final s = summarize(Ledger(), h, nov);
      expect(s.spentBy, {debtCategoryId: 20000});
      expect(s.debtPayments, 20000);
    });

    test('lançamento removido não conta', () {
      final e = entry(1, EntryKind.expense, 1000, '2026-11-02', splits: [const Split('lazer', 1000)])..voidedAt = 'x';
      expect(summarize(Ledger(entries: [e]), const [], nov).spent, 0);
    });
  });

  group('recorrentes', () {
    test('pendente até confirmar no mês; inativo não aparece; previsão não vira gasto real', () {
      final rent = Recurring(id: 1, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 10);
      final off = Recurring(id: 2, kind: EntryKind.expense, description: 'Academia', categoryId: 'saude', amount: 9000, day: 3, active: false);
      final pay = Recurring(id: 3, kind: EntryKind.income, description: 'Salário', categoryId: 'salario', amount: 300000, day: 5);
      final l = Ledger(recurring: [rent, off, pay]);
      expect(pendingRecurring(l, nov).map((r) => r.id), [3, 1]);
      var s = summarize(l, const [], nov);
      expect((s.spent, s.pendingExpenses, s.pendingIncome), (0, 120000, 300000));
      l.entries.add(entry(9, EntryKind.expense, 118000, '2026-11-10', splits: [const Split('moradia', 118000)])..recurringId = 1);
      s = summarize(l, const [], nov);
      expect((s.spent, s.pendingExpenses), (118000, 0));
      expect(pendingRecurring(l, '2026-12').map((r) => r.id), [3, 1], reason: 'no mês seguinte volta a ser previsão');
    });
  });

  group('limites', () {
    test('80% do limite pede atenção, com os dias que faltam', () {
      final p = limitPace('alimentacao', 60000, 48000, DateTime(2026, 11, 18), nov);
      expect(p.state, LimitState.attention);
      expect(p.daysLeft, 12);
      expect(limitMessage(p, 'Alimentação', (c) => 'R\$${c ~/ 100}'), 'Você já usou 80% do limite de alimentação. Faltam 12 dias para terminar o mês. Restam R\$120.');
    });

    test('ritmo que leva a estourar pede atenção; no começo do mês não alarma', () {
      expect(limitPace('lazer', 30000, 12000, DateTime(2026, 11, 10), nov).state, LimitState.attention, reason: '12000 em 10 dias → 36000 no mês');
      expect(limitPace('lazer', 30000, 12000, DateTime(2026, 11, 3), nov).state, LimitState.ok);
      expect(limitPace('lazer', 30000, 5000, DateTime(2026, 11, 10), nov).state, LimitState.ok);
    });

    test('passou do limite', () {
      final p = limitPace('lazer', 30000, 31000, DateTime(2026, 11, 20), nov);
      expect(p.state, LimitState.over);
      expect(p.available, -1000);
    });

    test('mês já fechado não tem dias restantes nem projeção', () {
      final p = limitPace('lazer', 30000, 20000, DateTime(2026, 11, 20), '2026-10');
      expect((p.daysLeft, p.projected, p.state), (0, 20000, LimitState.ok));
    });
  });

  group('comparação entre meses', () {
    test('média só dos meses com registro; diferença por categoria', () {
      final l = Ledger(entries: [
        entry(1, EntryKind.expense, 40000, '2026-07-05', splits: [const Split('alimentacao', 40000)]),
        entry(2, EntryKind.expense, 60000, '2026-10-05', splits: [const Split('alimentacao', 60000)]),
        entry(3, EntryKind.expense, 70000, '2026-11-05', splits: [const Split('alimentacao', 70000)]),
      ]);
      final t = trends(l, const [], nov).single;
      expect((t.current, t.average, t.monthsUsed, t.delta), (70000, 60000, 1, 10000), reason: 'setembro vazio não conta como zero; julho está fora da janela de 3 meses');
    });
  });

  group('classificação aprendida', () {
    test('mesma descrição, sem acento e com a primeira palavra; nunca troca receita por gasto', () {
      final l = Ledger(memory: {'mercado': 'alimentacao', 'uber centro': 'transporte', 'pix ana': 'renda-extra'});
      expect(normalizeDescription('  Mercado!  '), 'mercado');
      expect(normalizeDescription('Farmácia São João'), 'farmacia sao joao');
      expect(suggestCategory(l, 'MERCADO', income: false), 'alimentacao');
      expect(suggestCategory(l, 'Uber aeroporto', income: false), 'transporte');
      expect(suggestCategory(l, 'Pix Ana', income: false), isNull);
      expect(suggestCategory(l, 'Pix Ana', income: true), 'renda-extra');
      expect(suggestCategory(l, 'Padaria', income: false), isNull);
    });
  });

  group('estado do app', () {
    test('valida: data futura, partes que não somam, categoria do tipo errado, sem categoria', () async {
      final st = await fresh();
      Future<String?> add(EntryKind k, int a, String d, List<Split> s) async => (await st.addEntry(kind: k, amount: a, date: d, splits: s)).$2;
      expect(await add(EntryKind.expense, 1000, '2026-11-28', [const Split('lazer', 1000)]), contains('futuro'));
      expect(await add(EntryKind.expense, 1000, '2026-11-27', [const Split('lazer', 600), const Split('compras', 300)]), contains('somam'));
      expect(await add(EntryKind.expense, 1000, '2026-11-27', [const Split('salario', 1000)]), 'Categoria inválida para este tipo.');
      expect(await add(EntryKind.expense, 1000, '2026-11-27', const []), 'Escolha uma categoria.');
      expect(await add(EntryKind.expense, 0, '2026-11-27', [const Split('lazer', 0)]), contains('maior que zero'));
      expect(await add(EntryKind.transfer, 1000, '2026-11-27', const []), isNull, reason: 'transferência não leva categoria');
      expect(st.ledger.entries.single.splits, isEmpty);
    });

    test('parcelas só em gasto no crédito', () async {
      final st = await fresh();
      final (debit, _) = await st.addEntry(kind: EntryKind.expense, amount: 30000, date: '2026-11-20', method: PayMethod.debit, splits: [const Split('compras', 30000)], installments: 3);
      final (credit, _) = await st.addEntry(kind: EntryKind.expense, amount: 30000, date: '2026-11-20', method: PayMethod.credit, splits: [const Split('compras', 30000)], installments: 3);
      expect(debit!.installments, 1);
      expect(credit!.installments, 3);
      expect(st.earlierInstallmentsIn('2026-12'), [credit]);
    });

    test('corrigir a categoria ensina a sugestão e não muda os outros lançamentos', () async {
      final st = await fresh();
      final (a, _) = await st.addEntry(kind: EntryKind.expense, amount: 5000, date: '2026-11-20', description: 'Padaria', splits: [const Split(otherCategoryId, 5000)]);
      final (b, _) = await st.addEntry(kind: EntryKind.expense, amount: 7000, date: '2026-11-21', description: 'Padaria', splits: [const Split(otherCategoryId, 7000)]);
      expect(suggestCategory(st.ledger, 'padaria', income: false), otherCategoryId);
      await st.editEntry(b!, kind: EntryKind.expense, amount: 7000, date: '2026-11-21', description: 'Padaria', method: PayMethod.debit, splits: [const Split('alimentacao', 7000)], installments: 1);
      expect(suggestCategory(st.ledger, 'Padaria', income: false), 'alimentacao');
      expect(a!.splits.single.categoryId, otherCategoryId, reason: 'o histórico não muda sozinho');
    });

    test('remover e desfazer', () async {
      final st = await fresh();
      final (e, _) = await st.addEntry(kind: EntryKind.expense, amount: 5000, date: '2026-11-20', splits: [const Split('lazer', 5000)]);
      await st.voidEntry(e!);
      expect(st.summary(nov).spent, 0);
      expect(st.entriesIn(nov), isEmpty);
      await st.restoreEntry(e);
      expect(st.summary(nov).spent, 5000);
    });

    test('confirmar recorrente vira lançamento real com o valor de fato', () async {
      final st = await fresh();
      final r = await st.addRecurring(kind: EntryKind.expense, description: 'Internet', categoryId: 'moradia', amount: 10000, day: 15);
      expect(st.summary(nov).pendingExpenses, 10000);
      await st.confirmRecurring(r, amount: 10990, date: '2026-11-15');
      final s = st.summary(nov);
      expect((s.spent, s.pendingExpenses), (10990, 0));
    });

    test('categoria: padrão não exclui; personalizada em uso não exclui; sem uso exclui e leva limite e memória', () async {
      final st = await fresh();
      expect(await st.deleteCategory(st.category('lazer')!), contains('padrão'));
      final pet = await st.addCategory('Pet', icon: 'perfil');
      await st.setLimit(pet.id, 20000);
      final (e, _) = await st.addEntry(kind: EntryKind.expense, amount: 8000, date: '2026-11-20', description: 'Ração', splits: [Split(pet.id, 8000)]);
      expect(await st.deleteCategory(pet), contains('1 registro'));
      await st.voidEntry(e!);
      expect(await st.deleteCategory(pet), isNull);
      expect(st.limitOf(pet.id), isNull);
      expect(st.ledger.memory.containsValue(pet.id), isFalse);
    });

    test('salva e carrega (versão 3); arquivo da versão 2 abre com lançamentos vazios', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.startDemo();
      final again = AppState(store: store, clock: () => now);
      await again.load();
      expect(jsonDecode(store.data!)['version'], 3);
      expect(again.ledger.entries.length, st.ledger.entries.length);
      expect(again.summary(nov).spent, st.summary(nov).spent);
      expect(again.ledger.limits, st.ledger.limits);

      final old = jsonDecode(store.data!) as Map<String, dynamic>
        ..remove('ledger')
        ..['version'] = 2;
      final v2 = AppState(store: MemoryStore()..data = jsonEncode(old), clock: () => now);
      await v2.load();
      expect(v2.debts.length, 4);
      expect(v2.ledger.entries, isEmpty);
      expect(v2.ledger.categories.length, defaultCategories().length);
    });

    test('restaurar cópia antiga (sem lançamentos) não apaga os lançamentos daqui; cópia nova traz os dela', () async {
      final st = await fresh();
      await st.addEntry(kind: EntryKind.expense, amount: 5000, date: '2026-11-20', splits: [const Split('lazer', 5000)]);
      final copy = jsonDecode(st.exportJson()) as Map<String, dynamic>;
      await st.addEntry(kind: EntryKind.expense, amount: 7000, date: '2026-11-21', splits: [const Split('lazer', 7000)]);
      final old = Map<String, dynamic>.from(copy)..remove('ledger');
      await st.applyImport(st.previewImport(jsonEncode(old))!);
      expect(st.ledger.entries.length, 2);
      await st.applyImport(st.previewImport(jsonEncode(copy))!);
      expect(st.ledger.entries.length, 1);
    });

    test('trazer dados da conta mantém os lançamentos deste aparelho', () async {
      final st = await fresh();
      await st.addEntry(kind: EntryKind.expense, amount: 5000, date: '2026-11-20', splits: [const Split('lazer', 5000)]);
      final json = exportToLocalJson({'format': 'quita-conta-v1', 'debts': [], 'payments': []}, st);
      await st.applyImport(st.previewImport(json)!);
      expect(st.ledger.entries.length, 1);
    });

    test('exemplo: nenhuma data no futuro, recorrentes do mês e limites com ritmo', () async {
      for (final day in [1, 4, 27, 30]) {
        final t = DateTime(2026, 11, day, 10);
        final st = AppState(store: MemoryStore(), clock: () => t);
        await st.startDemo();
        expect(st.ledger.entries.every((e) => e.date.compareTo(isoDate(t)) <= 0), isTrue, reason: 'dia $day');
      }
      final st = AppState(store: MemoryStore(), clock: () => now);
      await st.startDemo();
      final s = st.summary(nov);
      expect(s.income, 420000);
      expect(pendingRecurring(st.ledger, nov).map((r) => r.description), ['Aluguel', 'Streaming']);
      expect(st.limitsIn(nov).firstWhere((p) => p.categoryId == 'alimentacao').state, LimitState.attention);
    });

    test('volume: 6.000 lançamentos salvam e carregam rápido', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.load();
      for (var i = 0; i < 6000; i++) {
        st.ledger.entries.add(entry(st.ledger.nextId(), EntryKind.expense, 1000 + i, isoDate(DateTime(2024, 1, 1).add(Duration(days: i % 1060))), splits: [const Split('alimentacao', 1)], desc: 'Compra $i'));
      }
      final w = Stopwatch()..start();
      await st.setName('Ana');
      final save = w.elapsedMilliseconds;
      w.reset();
      final again = AppState(store: store, clock: () => now);
      await again.load();
      final load = w.elapsedMilliseconds;
      w.reset();
      again.summary(nov);
      w.reset();
      again.trendsIn(nov);
      final sum = w.elapsedMilliseconds;
      // ignore: avoid_print
      print('6000 lançamentos: salvar ${save}ms, carregar ${load}ms, comparação de 4 meses ${sum}ms; ${(store.data!.length / 1024).round()} KB');
      expect(again.ledger.entries.length, 6000);
      expect(save + load, lessThan(2000));
      expect(sum, lessThan(300));
    });
  });
}
