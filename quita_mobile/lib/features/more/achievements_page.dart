import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';

/// Conquistas por abatimento comprovado por registros. Não pune regressão: o que foi conquistado fica.
class AchievementsPage extends StatelessWidget {
  const AchievementsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final pays = st.history.where((h) => h.kind == MoveKind.payment && !h.reversed).length;
    final paidOff = st.debts.where((d) => !d.open).length;
    final p = st.progress ?? 0;
    final items = [
      ('check', 'Primeiro pagamento', 'Registrado por você', pays >= 1),
      ('conquista', 'Primeira dívida quitada', paidOff > 0 ? '$paidOff quitada${paidOff > 1 ? 's' : ''}' : 'Ainda por vir', paidOff >= 1),
      ('plano', '25% do caminho', '${p.round()}% abatido', p >= 25),
      ('energia', 'Metade do caminho', '50% do total abatido', p >= 50),
      ('escudo', 'Liberdade', 'Todas as dívidas quitadas', st.debts.isNotEmpty && st.openDebts.isEmpty),
    ];
    return QPage(header: const SubHeader('Conquistas', subtitle: 'Cada passo real conta.'), children: [
      for (final (icon, title, text, ok) in items)
        QCard(
          borderColor: ok ? QColors.gold.withValues(alpha: .6) : null,
          child: Row(children: [
            IconTile(icon, size: 46, color: ok ? QColors.gold : context.q.muted),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.t.titleSmall), Text(ok ? 'Conquistado · $text' : text, style: context.t.bodySmall)])),
            if (ok) const StatusChip('Conquistado', tone: ChipTone.warn, icon: 'conquista'),
          ]),
        ),
      Text('O progresso conta pagamentos registrados contra o saldo atual. Corrigir saldos ou cadastrar novas dívidas muda o percentual.', style: context.t.bodySmall),
    ]);
  }
}
