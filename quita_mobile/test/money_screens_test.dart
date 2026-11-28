import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Split;
import 'package:quita/app/app.dart';
import 'package:quita/core/money.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/model.dart';

final fixedNow = DateTime(2026, 11, 27, 10);

Future<AppState> pump(WidgetTester t, {bool demo = true, Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final store = MemoryStore();
  final seed = AppState(store: store, clock: () => fixedNow);
  if (demo) {
    await seed.startDemo();
  } else {
    await seed.startOwn(name: 'Ana', budget: Budget(income: 300000, expenses: 150000, incomeDay: 5));
  }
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

void main() {
  testWidgets('Hoje mostra Meu dinheiro hoje; a página explica o cálculo e cabe em 360 dp', (t) async {
    final st = await pump(t, size: const Size(360, 800));
    final o = st.cashOutlook;
    await scrollTo(t, find.text('Meu dinheiro hoje'));
    expect(find.text(brl(o.available)), findsWidgets);
    await t.tap(find.text('Meu dinheiro hoje'));
    await t.pumpAndSettle();
    expect(find.text('Disponível até sábado, 05/12'), findsOneWidget);
    await scrollTo(t, find.text('O que já está comprometido'));
    await scrollTo(t, find.textContaining('Venceu 10/11 sem confirmação').first);
    expect(find.textContaining('Venceu 10/11 sem confirmação'), findsNWidgets(2), reason: 'aluguel e financiamento');
    await scrollTo(t, find.text('E se eu gastar?'));
    expect(t.takeException(), isNull);
  });

  testWidgets('e se eu gastar: cabe ou mostra de onde sairia', (t) async {
    final st = await pump(t);
    await scrollTo(t, find.text('Meu dinheiro hoje'));
    await t.tap(find.text('Meu dinheiro hoje'));
    await t.pumpAndSettle();
    await scrollTo(t, find.widgetWithText(TextField, 'Valor da compra'));
    await t.enterText(find.widgetWithText(TextField, 'Valor da compra'), '1');
    await t.pumpAndSettle();
    await scrollTo(t, find.textContaining('Cabe.'));
    final big = st.cashOutlook.available + 10000;
    await t.enterText(find.widgetWithText(TextField, 'Valor da compra'), centsToInput(big));
    await t.pumpAndSettle();
    await scrollTo(t, find.textContaining('Passa R\$'));
    expect(find.textContaining('Esse dinheiro sairia de'), findsOneWidget);
  });

  testWidgets('sem saldo: convida a informar e, depois de informar, calcula até o dia do salário', (t) async {
    final st = await pump(t, demo: false);
    expect(find.text('Quanto posso gastar?'), findsOneWidget);
    await t.tap(find.text('Quanto posso gastar?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Informar saldo'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Saldo hoje'), '800');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(st.accounts.single.balance, 80000);
    expect(find.text('Disponível até sábado, 05/12'), findsOneWidget);
    await scrollTo(t, find.textContaining('ainda não entram no cálculo'));
  });
}
