import 'package:material_ui/material_ui.dart';

import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../shared/widgets.dart';

/// Tela ainda não implementada no app nativo, ou recurso que depende de serviço externo.
/// Explica a dependência em vez de mostrar botões que não funcionam.
class PendingPage extends StatelessWidget {
  const PendingPage({super.key, required this.title, required this.icon, this.unavailable = false});
  final String title, icon;
  final bool unavailable;


  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return QPage(header: SubHeader(title), children: [
      Center(child: ArtTile(icon, size: 84)),
      Text(unavailable ? 'Indisponível nesta versão' : 'Chega na próxima etapa do app', style: context.t.titleLarge, textAlign: TextAlign.center),
      Text(
        unavailable
            ? 'O assistente precisa de um serviço configurado no servidor e do seu consentimento para usar dados minimizados. Ele nunca inventa saldos nem movimenta dinheiro. Enquanto isso, as dicas do app são locais e baseadas em regras.'
            : 'Esta tela chega numa próxima etapa do app nativo.',
        style: context.t.bodyLarge?.copyWith(color: q.muted),
        textAlign: TextAlign.center,
      ),
      SecondaryButton('Voltar', onPressed: () => Navigator.of(context).maybePop()),
    ]);
  }
}
