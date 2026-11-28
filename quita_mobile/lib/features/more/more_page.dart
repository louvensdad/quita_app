import 'package:material_ui/material_ui.dart';

import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../calendar/calendar_page.dart';
import '../negotiate/negotiate_page.dart';
import '../save/save_page.dart';
import '../simulate/simulate_page.dart';
import 'achievements_page.dart';
import 'connections_page.dart';
import 'help_page.dart';
import 'my_space_page.dart';
import 'pending_page.dart';

/// Mais: grade de duas colunas e linhas de IA, Conquistas e Ajuda. Subpáginas mantêm Mais ativo.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final items = <(String, String, Widget)>[
      ('guardar', 'Guardar', const SavePage()),
      ('calendario', 'Calendário', const CalendarPage()),
      ('simular', 'Simular', const SimulatePage()),
      ('negociar', 'Negociar', const NegotiatePage()),
      ('conexoes', 'Conexões', const ConnectionsPage()),
      ('perfil', 'Meu espaço', const MySpacePage()),
    ];
    return QPage(header: const QuitaAppBar(), children: [
      const PageTitle('Mais'),
      GridView(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 124),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (icon, label, page) in items)
            Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              child: QCard(
                onTap: () => shell.push(page),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [IconTile(icon), Text(label, style: context.t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)]),
              ),
            ),
        ],
      ),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ActionRow(icon: 'ia', title: 'Quita IA', subtitle: 'Indisponível: precisa de serviço configurado e do seu consentimento.', onTap: () => shell.push(const PendingPage(title: 'Quita IA', icon: 'ia', unavailable: true))),
          ActionRow(icon: 'conquista', title: 'Conquistas', iconColor: QColors.gold, onTap: () => shell.push(const AchievementsPage())),
          ActionRow(icon: 'escudo', title: 'Ajuda', subtitle: 'Como o Quita calcula e protege seus dados.', onTap: () => shell.push(const HelpPage())),
        ]),
      ),
    ]);
  }
}
