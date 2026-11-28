import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Split;
import 'package:quita/app/app.dart';
import 'package:quita/data/app_state.dart';
import 'package:quita/domain/model.dart';

void main() {
  testWidgets('avisos: nível e assunto visíveis, Entendi esconde, escolhas em 360 dp', (t) async {
    t.view.physicalSize = const Size(360, 800) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final store = MemoryStore();
    final now = DateTime(2026, 11, 27, 10);
    await (AppState(store: store, clock: () => now)).startDemo();
    final st = AppState(store: store, clock: () => now);
    await t.pumpWidget(QuitaApp(state: st));
    await st.load();
    await t.pumpAndSettle();
    await t.tap(find.text('Mais').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Meu espaço'));
    await t.pumpAndSettle();
    await t.tap(find.text('Avisos'));
    await t.pumpAndSettle();
    expect(find.text('Importante · vencimentos e dívidas'), findsWidgets);
    final before = st.alertList.length;
    await t.tap(find.text('Entendi').first);
    await t.pumpAndSettle();
    expect(st.alertList.length, before - 1);
    await t.pump(const Duration(seconds: 6)); // o aviso de confirmação some
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Escolher quais avisos receber'), 400, scrollable: find.byType(Scrollable).first, maxScrolls: 60);
    await t.tap(find.text('Escolher quais avisos receber'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('Só importantes'));
    await t.pumpAndSettle();
    expect(st.alertPrefs.minLevel, AlertLevel.danger);
    await t.scrollUntilVisible(find.text('Gastos acima do normal'), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Gastos acima do normal'));
    await t.pumpAndSettle();
    expect(st.alertPrefs.off, contains(AlertGroup.trends));
    await t.scrollUntilVisible(find.textContaining('Mostrar de novo'), 300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.textContaining('Mostrar de novo'));
    await t.pumpAndSettle();
    expect(st.alertPrefs.dismissed, isEmpty);
    expect(t.takeException(), isNull);
  });
}
