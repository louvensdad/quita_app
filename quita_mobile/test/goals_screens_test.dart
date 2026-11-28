import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quita/app/app.dart';
import 'package:quita/core/money.dart';
import 'package:quita/data/app_state.dart';

final fixedNow = DateTime(2026, 11, 27, 10);

Future<AppState> openSave(WidgetTester t, {Size size = const Size(360, 800)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final store = MemoryStore();
  await AppState(store: store, clock: () => fixedNow).startDemo();
  final st = AppState(store: store, clock: () => fixedNow);
  await t.pumpWidget(QuitaApp(state: st));
  await st.load();
  await t.pumpAndSettle();
  await t.tap(find.text('Mais').last);
  await t.pumpAndSettle();
  await t.tap(find.text('Guardar'));
  await t.pumpAndSettle();
  return st;
}

Future<void> scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 40);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Guardar: guardado separado do planejado; meta fora do prazo; escolher entre guardar e quitar muda o plano', (t) async {
    final st = await openSave(t);
    expect(t.takeException(), isNull);
    expect(find.text('Guardado (registrado por você)'), findsOneWidget);
    expect(find.textContaining('Planejado: R\$ 150,00 por mês (ainda não é guardado)'), findsOneWidget);
    expect(find.text('Metas e sonhos'), findsOneWidget);
    await scrollTo(t, find.text('Plano do mês para as metas'));
    expect(find.text('R\$ 250,00/mês'), findsOneWidget, reason: '150 + 75 + 25 planejados');

    await t.dragUntilVisible(find.text('Viagem'), find.byType(Scrollable).first, const Offset(0, 300));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'Guardar em 360 dp');
    await t.tap(find.text('Viagem'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'detalhe da meta em 360 dp');
    expect(find.text('Necessário para o prazo'), findsOneWidget);
    expect(find.textContaining('depois do prazo (jul/2027)'), findsOneWidget);
    expect(find.text('Conta digital (exemplo)'), findsOneWidget);
    expect(find.textContaining('ainda não está disponível'), findsOneWidget);

    final plan = st.budget.plan;
    await scrollTo(t, find.text('Planejar: guardar ou quitar'));
    await t.tap(find.text('Planejar: guardar ou quitar'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'a folha cabe em 360 dp');
    await t.scrollUntilVisible(find.text('Acelerar a quitação'), 150, scrollable: sheetList());
    await t.pumpAndSettle();
    expect(find.text('Sugerido'), findsOneWidget);
    await t.ensureVisible(find.text('Adiar parte da meta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Adiar parte da meta'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Aplicar esta escolha'), 200, scrollable: sheetList());
    await t.pumpAndSettle();
    await t.tap(find.text('Aplicar esta escolha'));
    await t.pumpAndSettle();
    expect(find.textContaining('o plano de dívidas passa de ${brl(plan)}'), findsOneWidget);
    await t.tap(find.text('Aplicar').last);
    await t.pumpAndSettle();
    final trip = st.goals.firstWhere((g) => g.name == 'Viagem');
    expect(trip.monthly + (st.budget.plan - plan), 7500, reason: 'o valor já planejado, dividido entre meta e dívidas');
    expect(st.budget.plan, greaterThan(plan));
    expect(st.saved(trip.id), 80000, reason: 'nada vira guardado sem registro');
  });

  testWidgets('nova meta com prioridade alta e banco aparece primeiro', (t) async {
    final st = await openSave(t);
    await t.tap(find.text('Nova meta'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Curso de inglês');
    await t.enterText(find.widgetWithText(TextFormField, 'Valor desejado'), '1200');
    await t.tap(find.text('Alta'));
    final sheet = sheetList();
    await t.scrollUntilVisible(find.widgetWithText(TextField, 'Onde o dinheiro fica (opcional)'), 200, scrollable: sheet);
    await t.enterText(find.widgetWithText(TextField, 'Onde o dinheiro fica (opcional)'), 'Banco Y');
    await t.scrollUntilVisible(find.text('Criar meta'), 200, scrollable: sheet);
    await t.pumpAndSettle();
    await t.tap(find.text('Criar meta'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final g = st.goals.last;
    expect([g.name, g.priority, g.bank, g.target], ['Curso de inglês', 0, 'Banco Y', 120000]);
    expect(st.goalsByPriority.first, g);
  });
}

Finder sheetList() => find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
