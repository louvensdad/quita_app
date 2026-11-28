import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Split;
import 'package:quita/app/app.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/ledger.dart';

final fixedNow = DateTime(2026, 11, 27, 10);

Future<AppState> pumpDemo(WidgetTester t, {Size size = const Size(390, 844), bool demo = true}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final store = MemoryStore();
  final seed = AppState(store: store, clock: () => fixedNow);
  if (demo) {
    await seed.startDemo();
  } else {
    await seed.startOwn(name: 'Ana', budget: seed.budget);
  }
  final st = AppState(store: store, clock: () => fixedNow);
  await t.pumpWidget(QuitaApp(state: st));
  await st.load();
  await t.pumpAndSettle();
  await t.tap(find.text('Orçamento').last);
  await t.pumpAndSettle();
  return st;
}

Future<void> scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first, maxScrolls: 40);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('orçamento mostra o registrado do mês, o aviso de limite e a comparação; cabe em 360 dp', (t) async {
    await pumpDemo(t, size: const Size(360, 800));
    expect(find.text('Novembro de 2026'), findsOneWidget);
    await scrollTo(t, find.textContaining('Você já usou'));
    expect(find.textContaining('Você já usou 91% do limite de alimentação'), findsOneWidget, reason: 'alimentação passou de 80% do limite');
    await scrollTo(t, find.text('Por categoria'));
    await scrollTo(t, find.text('Comparado aos meses anteriores'));
    await scrollTo(t, find.text('Planejado para o mês'));
    expect(t.takeException(), isNull);
    // mês anterior: fechado, sem recorrentes a confirmar
    await t.scrollUntilVisible(find.byTooltip('Mês anterior'), -300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byTooltip('Mês anterior'));
    await t.pumpAndSettle();
    expect(find.text('Outubro de 2026'), findsOneWidget);
    expect(find.text('Recorrentes'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('registrar um gasto: a categoria aprendida é sugerida e o total do mês muda', (t) async {
    final st = await pumpDemo(t);
    final before = st.summary('2026-11').spent;
    await t.tap(find.byTooltip('Novo lançamento'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Valor'), '45,90');
    await t.enterText(find.widgetWithText(TextFormField, 'Descrição'), 'mercado');
    await t.pumpAndSettle();
    expect(find.text('Sugerida pelo que você já classificou. Troque se não for.'), findsOneWidget);
    await scrollTo(t, find.text('Registrar'));
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    expect(find.text('Lançamento registrado.'), findsOneWidget);
    expect(st.summary('2026-11').spent, before + 4590);
    expect(st.ledger.entries.last.splits.single.categoryId, 'alimentacao');
  });

  testWidgets('transferência entre contas não pede categoria e não entra no gasto', (t) async {
    final st = await pumpDemo(t, demo: false);
    await t.tap(find.byTooltip('Novo lançamento'));
    await t.pumpAndSettle();
    await t.tap(find.text('Entre contas'));
    await t.pumpAndSettle();
    expect(find.text('Categoria'), findsNothing);
    expect(find.textContaining('Não conta como gasto nem como receita'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Valor'), '500');
    await scrollTo(t, find.text('Registrar'));
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    final s = st.summary('2026-11');
    expect((s.spent, s.transfers), (0, 50000));
  });

  testWidgets('confirmar um recorrente pela aba Orçamento', (t) async {
    final st = await pumpDemo(t);
    await scrollTo(t, find.text('Aluguel'));
    await t.tap(find.text('Aluguel'));
    await t.pumpAndSettle();
    expect(find.text('Confirmar Aluguel'), findsOneWidget);
    await scrollTo(t, find.text('Confirmar'));
    await t.tap(find.text('Confirmar'));
    await t.pumpAndSettle();
    expect(pendingRecurring(st.ledger, '2026-11').map((r) => r.description), ['Streaming']);
  });

  testWidgets('lista da categoria mostra o limite e permite mudar; corrigir e remover com desfazer', (t) async {
    final st = await pumpDemo(t);
    await scrollTo(t, find.text('Alimentação'));
    await t.tap(find.text('Alimentação').first);
    await t.pumpAndSettle();
    expect(find.text('Mudar limite'), findsOneWidget);
    await t.tap(find.text('Mudar limite'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Limite por mês'), '800');
    await t.tap(find.text('Salvar limite'));
    await t.pumpAndSettle();
    expect(st.limitOf('alimentacao'), 80000);
    await t.pump(const Duration(seconds: 6)); // o aviso do limite some
    await t.pumpAndSettle();
    await t.tap(find.text('Restaurante').first);
    await t.pumpAndSettle();
    expect(find.text('Corrigir lançamento'), findsOneWidget);
    await scrollTo(t, find.text('Remover lançamento'));
    await t.tap(find.text('Remover lançamento'));
    await t.pumpAndSettle();
    expect(st.entriesIn('2026-11', categoryId: 'alimentacao').length, 1);
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(st.entriesIn('2026-11', categoryId: 'alimentacao').length, 2);
    expect(t.takeException(), isNull);
  });
}
