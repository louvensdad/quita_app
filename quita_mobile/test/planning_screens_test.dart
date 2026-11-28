import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quita/app/app.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/engine.dart';

final fixedNow = DateTime(2026, 11, 27, 10);

Future<AppState> pump(WidgetTester t, {Size size = const Size(360, 800)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final store = MemoryStore();
  await AppState(store: store, clock: () => fixedNow).startDemo();
  final st = AppState(store: store, clock: () => fixedNow);
  await t.pumpWidget(QuitaApp(state: st));
  await st.load();
  await t.pumpAndSettle();
  return st;
}

Future<void> scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 40);
  await t.pumpAndSettle();
}

Future<void> scrollAll(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Plano: três estratégias, a inteligente com o motivo de cada dívida; previsão, salário e saúde abrem em 360 dp', (t) async {
    final st = await pump(t);
    await t.tap(find.text('Plano').last);
    await t.pumpAndSettle();
    expect(find.text('Inteligente'), findsWidgets);
    await t.tap(find.text('Inteligente').first);
    await t.pumpAndSettle();
    expect(st.method, Method.smart);
    await scrollTo(t, find.text('Ordem dos marcos'));
    await scrollTo(t, find.textContaining('Está atrasada').first);
    expect(t.takeException(), isNull);

    await t.dragUntilVisible(find.text('Previsão'), find.byType(Scrollable).first, const Offset(0, 300));
    await t.pumpAndSettle();
    await t.tap(find.text('Previsão'));
    await t.pumpAndSettle();
    expect(find.text('Saldo nas contas hoje'), findsOneWidget);
    expect(find.text('Confirmado'), findsWidgets);
    for (final w in ['30 dias', '3 meses', '12 meses']) {
      await t.tap(find.text(w));
      await t.pumpAndSettle();
      await scrollAll(t);
      expect(t.takeException(), isNull, reason: w);
      await t.dragUntilVisible(find.text(w), find.byType(Scrollable).first, const Offset(0, 500));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('Quita '), findsWidgets, reason: 'em 12 meses aparece a quitação');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('Plano do salário'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plano do salário'));
    await t.pumpAndSettle();
    expect(find.text('Renda prevista'), findsOneWidget);
    expect(find.text('Despesas fixas'), findsOneWidget);
    expect(find.text('Livre'), findsOneWidget);
    await t.tap(find.text('Próximo mês'));
    await t.pumpAndSettle();
    await scrollAll(t);
    expect(t.takeException(), isNull);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('Saúde financeira'));
    await t.pumpAndSettle();
    await t.tap(find.text('Saúde financeira'));
    await t.pumpAndSettle();
    expect(find.text('Sua etapa agora'), findsOneWidget);
    expect(find.textContaining('Não é pontuação de crédito'), findsNothing);
    await scrollAll(t);
    expect(find.textContaining('Não é pontuação de crédito'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('orçamento: mudar a renda mostra antes e depois e sugere o novo valor do plano', (t) async {
    final st = await pump(t);
    final plan = st.budget.plan;
    await t.tap(find.text('Plano').last);
    await t.pumpAndSettle();
    await scrollTo(t, find.text('Editar'));
    await t.tap(find.text('Editar'));
    await t.pumpAndSettle();
    expect(find.text('Antes e depois'), findsNothing, reason: 'sem mudança, nada a comparar');
    await t.enterText(find.widgetWithText(TextFormField, 'Renda mensal líquida'), '3800');
    await t.pumpAndSettle();
    final sheet = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.text('Antes e depois'), 200, scrollable: sheet);
    await t.pumpAndSettle();
    expect(find.text('Dívidas quitadas em'), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('no plano', findRichText: false).last, 200, scrollable: sheet);
    final use = find.textContaining(RegExp(r'^Usar R\$ .* no plano$'));
    expect(use, findsOneWidget);
    await t.tap(use);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Salvar orçamento'), 200, scrollable: sheet);
    await t.tap(find.text('Salvar orçamento'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(st.budget.income, 380000);
    expect(st.budget.plan, lessThan(plan), reason: 'a renda caiu R\$ 400 e o plano passava do disponível');
  });
}
