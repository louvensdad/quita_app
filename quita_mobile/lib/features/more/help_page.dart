import 'package:material_ui/material_ui.dart';

import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../domain/engine.dart';
import '../../shared/widgets.dart';

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) {
    const items = [
      ('Disponível não é saldo bancário', 'É a renda menos as despesas essenciais e a reserva. O Quita não vê sua conta no banco.'),
      ('Registrar pagamento não paga nada', 'Você anota o que pagou fora do app. Não há transferência, e o registro não prova o pagamento ao credor.'),
      ('Corrigir saldo não é pagamento', 'Use quando o credor informar outro valor. A correção fica no histórico, separada dos pagamentos.'),
      ('Como o plano é calculado', 'A cada mês aplicamos a taxa informada ao saldo, pagamos as parcelas e levamos o restante à primeira prioridade. Tudo em centavos. Sem multas, seguros, impostos nem novos gastos.'),
      ('Taxa não informada não é zero', 'A previsão fica marcada como otimista até você informar a taxa.'),
      ('Seus dados', 'Sem conta, tudo fica só neste aparelho. Nada é enviado a servidores, credores, bancos ou serviços de IA. Você pode apagar tudo em Meu espaço.'),
    ];
    return QPage(header: const SubHeader('Ajuda e privacidade'), children: [
      for (final (t, d) in items)
        QCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: context.t.titleSmall), const SizedBox(height: 4), Text(d, style: context.t.bodyMedium)])),
      Text('Motor financeiro $engineVersion, o mesmo da versão web.', style: context.t.bodySmall),
    ]);
  }
}
