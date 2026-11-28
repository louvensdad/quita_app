import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quita/app/app.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/data/reminders_service.dart';
import 'package:quita/domain/model.dart';
import 'package:quita/domain/reminders.dart';

final now = DateTime(2026, 11, 27, 10);
const on = ReminderSettings(enabled: true);

Future<(AppState, MemoryDeviceServices)> demo() async {
  final dev = MemoryDeviceServices();
  final st = AppState(store: MemoryStore(), clock: () => now, device: dev);
  await st.startDemo();
  return (st, dev);
}

void main() {
  group('plano de lembretes', () {
    test('desligado não agenda nada', () async {
      final (st, dev) = await demo();
      expect(dev.scheduled, isEmpty);
      expect(planReminders(st.debts, st.history, now, const ReminderSettings()), isEmpty);
    });

    test('um dia antes às 9h, pula vencimentos já passados e ordena por data', () async {
      final (st, _) = await demo();
      final r = planReminders(st.debts, st.history, now, on);
      // Em 27/11 só o dia 28 (Cartão de crédito) ainda vem em novembro: aviso em 27/11 às 9h já passou (agora são 10h).
      expect(r.first.when, DateTime(2026, 12, 9, 9)); // Financiamento Caixa, dia 10
      expect(r.where((x) => x.when.month == 11), isEmpty);
      expect(r.length, 4 * 2 + 1 - 1, reason: '4 dívidas x 3 meses, menos os 4 de novembro (3 atrasadas e 1 com horário passado)');
      expect([...r]..sort((a, b) => a.when.compareTo(b.when)), r);
      expect(r.map((x) => x.id).toSet().length, r.length);
    });

    test('valores ocultos por padrão; aparecem só se a pessoa escolher', () async {
      final (st, _) = await demo();
      final hidden = planReminders(st.debts, st.history, now, on);
      expect(hidden.any((x) => x.body.contains(r'R$')), isFalse);
      final shown = planReminders(st.debts, st.history, now, on.copyWith(showValues: true));
      expect(shown.firstWhere((x) => x.payload == 'debt:3').body, contains(r'R$ 350,00'));
    });

    test('pagamento do mês registrado tira o aviso do mês', () async {
      final (st, _) = await demo();
      final d = st.debts.firstWhere((d) => d.dueDay == 28);
      final early = DateTime(2026, 11, 20, 8);
      expect(planReminders(st.debts, st.history, early, on).where((x) => x.payload == 'debt:${d.id}' && x.when.month == 11), hasLength(1));
      await st.registerPayment(d, d.minimum, '2026-11-20');
      expect(planReminders(st.debts, st.history, early, on).where((x) => x.payload == 'debt:${d.id}' && x.when.month == 11), isEmpty);
    });

    test('vencimento 31 em fevereiro avisa no dia 27 (no dia 28 se escolher "no dia")', () {
      final d = Debt(id: 9, name: 'X', balance: 10000, minimum: 1000, dueDay: 31, createdAt: '2027-01-01');
      final jan = DateTime(2027, 1, 31, 12);
      final r = planReminders([d], [], jan, on);
      expect(r.first.when, DateTime(2027, 2, 27, 9));
      expect(planReminders([d], [], jan, on.copyWith(daysBefore: 0)).first.when, DateTime(2027, 2, 28, 9));
    });

    test('limite de 60 agendamentos', () {
      final many = [for (var i = 1; i <= 30; i++) Debt(id: i, name: 'D$i', balance: 1000, minimum: 100, dueDay: 15, createdAt: '2026-11-01')];
      expect(planReminders(many, [], DateTime(2026, 11, 1), on).length, maxReminders);
    });
  });

  group('estado e aparelho', () {
    test('ligar pede permissão; negada continua desligado', () async {
      final (st, dev) = await demo();
      dev.permission = false;
      expect(await st.setReminders(on), isFalse);
      expect(st.reminders.enabled, isFalse);
      expect(dev.scheduled, isEmpty);
      dev.permission = true;
      expect(await st.setReminders(on), isTrue);
      expect(dev.scheduled, isNotEmpty);
    });

    test('mudanças reagendam: pagamento, dívida excluída, apagar tudo', () async {
      final (st, dev) = await demo();
      await st.setReminders(on);
      final n = dev.scheduled.length;
      await st.deleteDebt(st.debts.first);
      expect(dev.scheduled.length, lessThan(n));
      await st.eraseAll();
      expect(dev.scheduled, isEmpty);
      expect(st.reminders.enabled, isFalse);
    });

    test('configuração persiste e reagenda ao abrir', () async {
      final store = MemoryStore();
      final dev = MemoryDeviceServices();
      final a = AppState(store: store, clock: () => now, device: dev);
      await a.startDemo();
      await a.setReminders(on.copyWith(daysBefore: 3));
      final dev2 = MemoryDeviceServices();
      final b = AppState(store: store, clock: () => now, device: dev2);
      await b.load();
      expect(b.reminders.daysBefore, 3);
      expect(dev2.scheduled.length, dev.scheduled.length);
    });
  });

  group('.ics', () {
    test('12 meses por dívida, datas válidas, sem valores por padrão, linhas dobradas em 75 bytes', () async {
      final (st, dev) = await demo();
      await st.shareIcs(values: false);
      final (name, ics) = dev.shared.single;
      expect(name, 'quita-vencimentos.ics');
      expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      expect('BEGIN:VEVENT'.allMatches(ics).length, 4 * 12 - 3, reason: 'os vencimentos de novembro que já passaram (10, 22, 25) ficam de fora');
      expect(ics, contains('DTSTART;VALUE=DATE:20261128'));
      expect(ics, contains('DTSTART;VALUE=DATE:20270228'), reason: 'dia 28 em fevereiro');
      expect(ics, isNot(contains(r'R$')));
      for (final line in ics.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
      }
      final withValues = icsCalendar(st.debts, now, values: true);
      expect(withValues, contains(r'Parcela planejada de R$ 200\,00'));
    });
  });

  testWidgets('toque no lembrete abre a dívida na aba Dívidas', (t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final dev = MemoryDeviceServices();
    final store = MemoryStore();
    await AppState(store: store, clock: () => now).startDemo();
    final st = AppState(store: store, clock: () => now, device: dev);
    await t.pumpWidget(QuitaApp(state: st));
    await st.load();
    await t.pumpAndSettle();
    dev.tap('debt:2');
    await t.pumpAndSettle();
    expect(find.text('PicPay'), findsWidgets);
    expect(find.text('Registrar pagamento'), findsWidgets);
  });
}
