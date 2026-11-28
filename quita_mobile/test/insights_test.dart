import 'package:flutter_test/flutter_test.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/data/reminders_service.dart';
import 'package:quita/domain/cash.dart';
import 'package:quita/domain/insights.dart';
import 'package:quita/domain/ledger.dart';
import 'package:quita/domain/model.dart';
import 'package:quita/domain/reminders.dart';

final now = DateTime(2026, 11, 20, 10);
int _id = 1;

Entry ex(String date, int amount, String cat, {String desc = '', int inst = 1, int? rec, PayMethod m = PayMethod.debit}) =>
    Entry(id: _id++, kind: EntryKind.expense, amount: amount, date: date, description: desc, method: m, splits: [Split(cat, amount)], installments: inst, recurringId: rec, createdAt: '2026-01-01T00:00:00');

CashOutlook cashOf(Ledger l, {int balance = 500000, Budget? b}) =>
    outlook(l: l, accounts: [CashAccount(id: 1, name: 'C', kind: AccountKind.checking, balance: balance, updatedAt: '2026-11-20T09:00:00')], debts: const [], debtHistory: const [], budget: b ?? Budget(), reserveSavedThisMonth: 0, now: now);

List<QuitaAlert> run(Ledger l, {int balance = 500000, Budget? b, String? priority}) =>
    spendingAlerts(l: l, history: const [], budget: b ?? Budget(income: 300000), cash: cashOf(l, balance: balance, b: b), now: now, priority: priority);

QuitaAlert? find(List<QuitaAlert> a, String id) => a.where((x) => x.id == id).firstOrNull;

void main() {
  group('falta de dinheiro', () {
    test('importante quando o saldo não cobre o que vence antes do recebimento; a assinatura muda com o valor', () {
      final l = Ledger(recurring: [Recurring(id: 900, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 25)]);
      expect(find(run(l, balance: 200000), 'cash-short'), isNull);
      final a = find(run(l, balance: 70000), 'cash-short')!;
      expect(a.level, AlertLevel.danger);
      expect(a.title, 'Pode faltar dinheiro antes do fim do mês', reason: 'sem salário previsto, a janela vai até o fim do mês');
      expect(a.text, contains('Faltam cerca de R\$ 500,00'));
      expect(find(run(l, balance: 69000), 'cash-short')!.signature, a.signature, reason: 'R\$ 10 a mais não é informação nova');
      expect(find(run(l, balance: 10000), 'cash-short')!.signature, isNot(a.signature));
    });
  });

  group('limites e gastos acima do normal', () {
    test('limite em atenção vira aviso; acima da média só com 2 meses de base e sem repetir o limite', () {
      final l = Ledger(entries: [
        ex('2026-09-05', 30000, 'lazer'), ex('2026-10-05', 30000, 'lazer'), ex('2026-11-05', 50000, 'lazer'),
        ex('2026-10-05', 40000, 'transporte'), ex('2026-11-05', 80000, 'transporte'),
        ex('2026-09-05', 40000, 'alimentacao'), ex('2026-10-05', 40000, 'alimentacao'), ex('2026-11-05', 52000, 'alimentacao'),
      ], limits: {'alimentacao': 60000});
      final a = run(l);
      expect(find(a, 'limit-alimentacao')!.level, AlertLevel.warn);
      expect(find(a, 'trend-alimentacao'), isNull, reason: 'o limite já avisou');
      expect(find(a, 'trend-lazer')!.text, 'R\$ 500,00 neste mês, contra uma média de R\$ 300,00 nos 2 meses anteriores. Quer ver onde dá para ajustar?');
      expect(find(a, 'trend-transporte')!.text, startsWith('R\$ 800,00 neste mês, contra uma média de R\$ 200,00'), reason: 'setembro tem registros e nada de transporte: conta como zero');
    });

    test('parcela de compra antiga não conta como gasto acima do normal', () {
      final l = Ledger(entries: [
        ex('2026-08-05', 30000, 'lazer'), ex('2026-09-05', 30000, 'lazer'), ex('2026-10-05', 30000, 'lazer'), ex('2026-11-05', 30000, 'lazer'),
        ex('2026-09-14', 120000, 'compras', inst: 6, m: PayMethod.credit),
      ]);
      expect(run(l).where((a) => a.id.startsWith('trend-')), isEmpty);
    });

    test('sem 2 meses anteriores com registro, não compara', () {
      final l = Ledger(entries: [ex('2026-10-05', 40000, 'transporte'), ex('2026-11-05', 80000, 'transporte')]);
      expect(find(run(l), 'trend-transporte'), isNull);
    });
  });

  group('cobranças que se repetem', () {
    test('mesma descrição e valor parecido em 3 de 4 meses; valor variando ou já recorrente não', () {
      final l = Ledger(entries: [
        for (final m in ['08', '09', '10']) ex('2026-$m-03', 3990, 'assinaturas', desc: 'Música'),
        for (final (m, v) in [('09', 3000), ('10', 3300), ('11', 3000)]) ex('2026-$m-03', v, 'lazer', desc: 'Cinema'),
        for (final m in ['09', '10', '11']) ...[ex('2026-$m-08', 30000, 'alimentacao', desc: 'Mercado'), ex('2026-$m-20', 30000, 'alimentacao', desc: 'Mercado')],
        for (final m in ['09', '10', '11']) ex('2026-$m-04', 5000, 'saude', desc: 'Academia'),
        for (final m in ['09', '10', '11']) ex('2026-$m-06', 2990, 'assinaturas', desc: 'Nuvem', rec: 77),
      ], recurring: [Recurring(id: 78, kind: EntryKind.expense, description: 'academia', categoryId: 'saude', amount: 5000, day: 4)]);
      expect(repeatedCharges(l, now).map((r) => (r.description, r.typical, r.months)), [('Música', 3990, 3)]);
    });

    test('aviso só com 2 ou mais; conta as assinaturas recorrentes', () {
      final one = Ledger(entries: [for (final m in ['09', '10', '11']) ex('2026-$m-03', 3990, 'assinaturas', desc: 'Música')]);
      expect(find(run(one), 'repeated'), isNull);
      one.recurring.add(Recurring(id: 5, kind: EntryKind.expense, description: 'Streaming', categoryId: 'assinaturas', amount: 3990, day: 15));
      final a = find(run(one), 'repeated')!;
      expect(a.title, '2 cobranças se repetem todo mês');
      expect(a.text, startsWith('Streaming, Música: cerca de R\$ 79,80 por mês.'));
    });
  });

  group('parcelados', () {
    test('parcelas futuras por mês; atenção a partir de 20% da renda', () {
      final l = Ledger(entries: [ex('2026-11-02', 120000, 'compras', inst: 6, m: PayMethod.credit), ex('2026-10-02', 60000, 'compras', inst: 3, m: PayMethod.credit)]);
      expect(futureInstallments(l, now), [('2026-12', 40000), ('2027-01', 20000), ('2027-02', 20000), ('2027-03', 20000), ('2027-04', 20000)]);
      final a = find(run(l), 'installments')!;
      expect(a.level, AlertLevel.info, reason: '400 de 3000 = 13%');
      expect(a.text, 'Compras parceladas tomam até R\$ 400,00 por mês (13% da renda), até abril. Veja o impacto antes de assumir outra.');
      expect(find(run(l, b: Budget(income: 150000)), 'installments')!.level, AlertLevel.warn);
    });
  });

  group('oportunidade de economizar', () {
    test('volta à própria média nas categorias flexíveis, até R\$ 300; some quando falta dinheiro', () {
      final l = Ledger(entries: [
        ex('2026-09-05', 30000, 'lazer'), ex('2026-10-05', 30000, 'lazer'), ex('2026-11-05', 42000, 'lazer'),
        ex('2026-09-06', 20000, 'compras'), ex('2026-10-06', 20000, 'compras'), ex('2026-11-06', 26550, 'compras'),
      ]);
      final a = find(run(l, priority: 'o Cartão Nubank'), 'saving')!;
      expect(a.title, 'Dá para guardar R\$ 180,00 este mês');
      expect(a.text, endsWith('para a sua reserva ou para adiantar o Cartão Nubank.'));
      l.recurring.add(Recurring(id: 9, kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 900000, day: 25));
      expect(find(run(l), 'saving'), isNull);
    });
  });

  group('preferências e repetição', () {
    Future<AppState> shortOfCash() async {
      var clock = now;
      final st = AppState(store: MemoryStore(), clock: () => clock, device: MemoryDeviceServices());
      await st.load();
      await st.startOwn(name: 'Ana', budget: Budget(income: 300000));
      await st.addAccount(name: 'C', kind: AccountKind.checking, balance: 50000);
      await st.addRecurring(kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 25);
      return st;
    }

    test('Entendi esconde até os números mudarem; assunto desligado e nível mínimo filtram', () async {
      final st = await shortOfCash();
      final a = st.alertList.firstWhere((a) => a.id == 'cash-short');
      await st.dismissAlert(a);
      expect(st.alertList.any((x) => x.id == 'cash-short'), isFalse);
      await st.updateAccount(st.accounts.single, name: 'C', kind: AccountKind.checking, balance: 10000, counts: true);
      expect(st.alertList.any((x) => x.id == 'cash-short'), isTrue, reason: 'faltar mais é informação nova');
      await st.setAlertGroup(AlertGroup.cash, false);
      expect(st.alertList.any((x) => x.id == 'cash-short'), isFalse);
      await st.setAlertGroup(AlertGroup.cash, true);
      await st.setAlertMinLevel(AlertLevel.danger);
      expect(st.alertList.every((x) => x.level == AlertLevel.danger), isTrue);
      expect(st.allAlerts.length, greaterThanOrEqualTo(st.alertList.length));
    });

    test('importante vira notificação uma vez por situação, só com lembretes ligados', () async {
      final dev = MemoryDeviceServices();
      var clock = now;
      final st = AppState(store: MemoryStore(), clock: () => clock, device: dev);
      await st.load();
      await st.startOwn(name: 'Ana', budget: Budget(income: 300000));
      await st.addAccount(name: 'C', kind: AccountKind.checking, balance: 50000);
      await st.addRecurring(kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 25);
      expect(dev.scheduled.where((s) => s.payload == 'money'), isEmpty, reason: 'lembretes desligados');
      await st.setReminders(const ReminderSettings(enabled: true));
      final push = dev.scheduled.where((s) => s.payload == 'money').single;
      expect(push.when, now.add(const Duration(minutes: 30)), reason: 'já passou das 9h e não é noite');
      expect(push.body, isNot(contains('R\$')), reason: 'sem valores na tela bloqueada');
      clock = now.add(const Duration(hours: 2));
      await st.setName('Ana');
      expect(dev.scheduled.where((s) => s.payload == 'money'), isEmpty, reason: 'já avisou desta situação');
      await st.setPushImportant(false);
      expect(dev.scheduled.where((s) => s.payload == 'money'), isEmpty);
    });

    test('preferências sobrevivem a salvar e carregar', () async {
      final store = MemoryStore();
      final st = AppState(store: store, clock: () => now);
      await st.startDemo();
      await st.setAlertGroup(AlertGroup.trends, false);
      await st.setAlertMinLevel(AlertLevel.warn);
      final again = AppState(store: store, clock: () => now);
      await again.load();
      expect(again.alertPrefs.off, {AlertGroup.trends});
      expect(again.alertPrefs.minLevel, AlertLevel.warn);
    });

    test('exemplo: avisos de gastos aparecem junto com os de dívidas, o mais grave primeiro', () async {
      final st = AppState(store: MemoryStore(), clock: () => DateTime(2026, 11, 27, 10));
      await st.startDemo();
      final ids = st.alertList.map((a) => a.id).toList();
      expect(ids, containsAll(['limit-alimentacao', 'repeated']));
      expect(st.alertList.firstWhere((a) => a.id == 'repeated').text, isNot(contains('Mercado')));
      expect(ids, isNot(contains('installments')), reason: 'R\$ 200 de parcela é menos de 5% da renda de R\$ 4.200');
      final levels = st.alertList.map((a) => a.level.index).toList();
      expect(levels, [...levels]..sort());
    });
  });
}
