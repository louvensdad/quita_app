import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quita/app/app.dart';
import 'package:quita/app/theme.dart';
import 'package:quita/shared/widgets.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/model.dart';

final fixedNow = DateTime(2026, 11, 27, 10);

Future<AppState> pumpApp(WidgetTester t, {MemoryStore? store, Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final st = AppState(store: store ?? MemoryStore(), clock: () => fixedNow);
  await t.pumpWidget(QuitaApp(state: st));
  await st.load();
  await t.pumpAndSettle();
  return st;
}

void main() {
  testWidgets('primeiro acesso: apresentação, escolha e exemplos levam à tela Hoje', (t) async {
    final st = await pumpApp(t);
    expect(find.text('Organize'), findsOneWidget);
    expect(find.text('Já tenho uma conta'), findsOneWidget);
    await t.tap(find.text('Pular'));
    await t.pumpAndSettle();
    expect(find.text('Como você quer começar?'), findsOneWidget);
    await t.tap(find.text('Explorar com exemplos'));
    await t.pumpAndSettle();
    expect(st.demo, isTrue);
    expect(find.text('Dados de exemplo'), findsOneWidget);
    expect(find.text('Disponível no orçamento'), findsOneWidget);
    expect(find.text(r'R$ 1.650,00'), findsOneWidget); // 4200 − 2300 − 250
  });

  testWidgets('login sem provedor: explica e oferece continuar sem conta', (t) async {
    await pumpApp(t);
    await t.tap(find.text('Já tenho uma conta'));
    await t.pumpAndSettle();
    expect(find.text('Login ainda não configurado no app'), findsOneWidget);
    final btn = t.widget<FilledButton>(find.ancestor(of: find.text('Continuar para entrar'), matching: find.byType(FilledButton)));
    expect(btn.onPressed, isNull);
    await t.tap(find.text('Continuar sem conta'));
    await t.pumpAndSettle();
    expect(find.text('Organize'), findsOneWidget);
  });

  testWidgets('dados próprios começam sem dívidas e calculam o disponível', (t) async {
    final st = await pumpApp(t);
    await t.tap(find.text('Pular'));
    await t.pumpAndSettle();
    await t.tap(find.text('Usar meus números'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Renda mensal líquida'), '3000');
    await t.enterText(find.widgetWithText(TextFormField, 'Despesas essenciais'), '1800');
    await t.enterText(find.widgetWithText(TextFormField, 'Reserva mensal'), '200');
    await t.pump();
    expect(find.text(r'R$ 1.000,00'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Continuar'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(st.onboarded, isTrue);
    expect(st.demo, isFalse);
    expect(st.debts, isEmpty);
    expect(st.budget.plan, 100000);
    await t.scrollUntilVisible(find.text('Cadastre a primeira dívida'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Cadastre a primeira dívida'), findsOneWidget);
  });

  testWidgets('barra inferior: cinco abas e Mais com subpáginas', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    await pumpApp(t, store: store);
    for (final l in ['Hoje', 'Dívidas', 'Plano', 'Orçamento', 'Mais']) {
      expect(find.text(l), findsWidgets);
    }
    await t.tap(find.text('Dívidas').last);
    await t.pumpAndSettle();
    expect(find.text('Total em aberto'), findsOneWidget);
    expect(find.text(r'R$ 12.180,00'), findsOneWidget);
    expect(find.text('Atrasadas (3)'), findsOneWidget); // dias 10, 22 e 25 já passaram em 27/11 sem pagamento
    await t.tap(find.text('Plano').last);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Seu plano atual'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Seu plano atual'), findsOneWidget);
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Reserva de emergência'), findsOneWidget);
    expect(find.text('Registrar valor guardado'), findsOneWidget);
    expect(find.text('Depositar agora'), findsNothing);
  });

  testWidgets('telas de Mais abrem em 360 dp sem estouro e sem botões fictícios', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    await pumpApp(t, store: store, size: const Size(360, 800));
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    final checks = {
      'Guardar': 'Metas e sonhos',
      'Calendário': 'Novembro de 2026',
      'Simular': 'Bico extra',
      'Negociar': 'Proposta recebida',
      'Conexões': 'Open Finance',
    };
    for (final e in checks.entries) {
      await t.tap(find.text(e.key));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'estouro em ${e.key}');
      expect(find.text(e.value), findsWidgets, reason: e.key);
      expect(find.text('Conectar'), findsNothing);
      await t.scrollUntilVisible(find.byType(SizedBox).last, 400, scrollable: find.byType(Scrollable).first, maxScrolls: 30);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'estouro ao rolar ${e.key}');
      await t.tap(find.byTooltip('Voltar'));
      await t.pumpAndSettle();
    }
  });

  testWidgets('simular: atalho muda o cenário e aplicar exige confirmação', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    final st = await pumpApp(t, store: store);
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Simular'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bico extra'));
    await t.pumpAndSettle();
    expect(find.text(r'+ R$ 200,00 por mês'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Pagamento mensal'), '1600');
    await t.pumpAndSettle();
    final apply = find.text('Aplicar valor mensal e estratégia');
    await t.scrollUntilVisible(apply, 300, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await t.pumpAndSettle();
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(find.text('Aplicar ao seu plano?'), findsOneWidget);
    await t.tap(find.text('Aplicar'));
    await t.pumpAndSettle();
    expect(st.budget.plan, 160000);
    expect(st.history, isEmpty, reason: 'eventos não viram pagamento');
  });

  testWidgets('negociar: parcela acima do que cabe mostra alerta', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    await pumpApp(t, store: store);
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Negociar'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Valor da parcela'), '900');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.textContaining('não cabe no orçamento'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining(r'sobram R$ 880,00'), findsOneWidget);
  });

  testWidgets('pagamento registrado reduz o saldo e pode ser desfeito por reversão', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    final st = await pumpApp(t, store: store);
    final d = st.debts.first;
    await st.registerPayment(d, 18000, '2026-11-20');
    await t.pumpAndSettle();
    expect(d.balance, 124000 - 18000);
    expect(st.progress, isNotNull);
    final m = st.history.last;
    await st.undo(m);
    expect(d.balance, 124000);
    expect(st.history.where((h) => h.kind == MoveKind.reversal).length, 1);
    expect(m.reversed, isTrue);
    // persistido: recarregar do armazenamento mantém o histórico
    final again = AppState(store: store, clock: () => fixedNow);
    await again.load();
    expect(again.history.length, 2);
    expect((jsonDecode(store.data!) as Map)['debts'], isNotEmpty);
  });

  testWidgets('modo discreto mascara valores', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    final st = await pumpApp(t, store: store);
    expect(find.text(r'R$ 1.650,00'), findsOneWidget);
    await st.togglePrivacy();
    await t.pumpAndSettle();
    expect(find.text(r'R$ 1.650,00'), findsNothing);
    expect(find.text(r'R$ ••••'), findsWidgets);
  });

  testWidgets('telas cabem em 360 dp sem estouro', (t) async {
    final store = MemoryStore();
    final seed = AppState(store: store, clock: () => fixedNow);
    await seed.startDemo();
    await pumpApp(t, store: store, size: const Size(360, 800));
    for (final l in ['Dívidas', 'Plano', 'Orçamento', 'Mais', 'Hoje']) {
      await t.tap(find.text(l).last);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'estouro em $l');
    }
  });

  testWidgets('barra de progresso ocupa a largura toda e pinta a fração', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: const Scaffold(body: SizedBox(width: 300, child: Column(children: [QProgressBar(value: .25)]))),
    ));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(QProgressBar)).width, 300);
    expect(t.getSize(find.byType(FractionallySizedBox)), const Size(300, 10));
    final fill = find.descendant(of: find.byType(FractionallySizedBox), matching: find.byType(DecoratedBox));
    expect(t.getSize(fill), const Size(75, 10));
  });
}
