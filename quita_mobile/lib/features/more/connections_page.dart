import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../shared/widgets.dart';
import '../budget/budget_page.dart';
import '../account/account_actions.dart';
import '../debts/debt_form_page.dart';

/// Contas e conexões: estado honesto da sessão e do Open Finance, entrada manual e cópia dos dados.
/// Nenhum banco aparece como "conectável" sem fornecedor autorizado e consentimento real.
class ConnectionsPage extends StatelessWidget {
  const ConnectionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    return QPage(header: const SubHeader('Contas e conexões'), children: [
      const AccountCard(),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconTile('conexoes', size: 48),
            const SizedBox(width: 12),
            Expanded(child: Text('Open Finance', style: context.t.titleMedium)),
            const StatusChip('Indisponível', tone: ChipTone.neutral),
          ]),
          const SizedBox(height: 10),
          Text(
            'Importar contas, gastos e dívidas direto do banco exige uma instituição autorizada pelo Banco Central e o seu consentimento no app do banco, com prazo e finalidade. O Quita ainda não tem esse fornecedor, por isso não mostra bancos para conectar.',
            style: context.t.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text('O Quita nunca pede a senha do seu banco.', style: context.t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: q.text)),
        ]),
      ),
      const SectionTitle('Contas conectadas'),
      Text('Nenhuma. Só aparecem aqui conexões reais, com a fonte, a última atualização e a opção de revogar o consentimento a qualquer momento.', style: context.t.bodyMedium),
      const SectionTitle('Enquanto isso, cadastre à mão'),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ActionRow(icon: 'dividas', title: 'Cadastrar dívida', subtitle: 'Saldo, taxa, parcela e vencimento.', onTap: () => shell.push(const DebtFormPage())),
          ActionRow(icon: 'orcamento', title: 'Renda e despesas', subtitle: 'O orçamento do mês.', onTap: () => showBudgetSheet(context)),
          ActionRow(icon: 'check', title: 'Conferir saldos', subtitle: 'Compare com o extrato do credor e confirme.', onTap: () => shell.goTab(QTab.debts)),
        ]),
      ),
      const SectionTitle('Cópia dos dados'),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ActionRow(
            icon: 'exportar',
            title: 'Copiar meus dados',
            subtitle: 'Gera um texto com tudo do app para guardar ou levar a outro aparelho.',
            onTap: () async {
              final ok = await confirmSheet(context,
                  title: 'Copiar os dados?',
                  text: 'O texto vai para a área de transferência com dívidas, pagamentos, orçamento e caixinhas. Cole num lugar seguro (por exemplo, uma nota protegida) e depois copie outra coisa para limpar a área de transferência.',
                  confirm: 'Copiar');
              if (!ok) return;
              await Clipboard.setData(ClipboardData(text: st.exportJson()));
              if (context.mounted) toast(context, 'Dados copiados. Nada foi enviado para a internet.');
            },
          ),
          ActionRow(icon: 'adicionar', title: 'Restaurar de uma cópia', subtitle: 'Cole o texto copiado e revise antes de substituir.', onTap: () => showImportSheet(context)),
        ]),
      ),
      Text('A cópia não leva senha nem token de acesso: a sessão da conta fica no armazenamento seguro do aparelho e nunca entra na cópia.', style: context.t.bodySmall),
    ]);
  }
}

/// Colar uma cópia, ver o que ela traz (e possíveis duplicadas) e só então substituir.
Future<void> showImportSheet(BuildContext context) async {
  final st = AppScope.read(context);
  final text = TextEditingController();
  ImportPreview? preview;
  String? error;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: ListView(shrinkWrap: true, children: [
          Text('Restaurar de uma cópia', style: ctx.t.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: text,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(labelText: 'Cole aqui o texto da cópia', errorText: error),
            onChanged: (_) => set(() {
              preview = null;
              error = null;
            }),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final c = await Clipboard.getData(Clipboard.kTextPlain);
                  set(() {
                    text.text = c?.text ?? '';
                    preview = null;
                    error = null;
                  });
                },
                child: const Text('Colar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => set(() {
                  preview = st.previewImport(text.text);
                  error = preview == null ? 'Este texto não é uma cópia válida do Quita.' : null;
                }),
                child: const Text('Revisar'),
              ),
            ),
          ]),
          if (preview != null) ...[
            const SizedBox(height: 16),
            Text('A cópia traz', style: ctx.t.titleSmall),
            KeyValueRow('Dívidas', '${preview!.debts}'),
            KeyValueRow('Registros de pagamento e correção', '${preview!.movements}'),
            KeyValueRow('Caixinhas', '${preview!.goals}'),
            if (preview!.state.demo) Text('É uma cópia de dados de exemplo.', style: ctx.t.bodySmall),
            if (preview!.duplicates.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Já existem aqui dívidas com o mesmo nome: ${preview!.duplicates.join(', ')}. Ao substituir, fica só a versão da cópia, sem duplicar.', style: ctx.t.bodyMedium?.copyWith(color: ctx.q.warnInk)),
            ],
            const SizedBox(height: 8),
            Text('Tudo o que está neste aparelho será substituído pelo conteúdo da cópia.', style: ctx.t.bodyMedium?.copyWith(color: ctx.q.dangerInk, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ctx.q.dangerInk, foregroundColor: Theme.of(ctx).brightness == Brightness.dark ? QColors.background : Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Substituir dados deste aparelho'),
            ),
          ],
        ]),
      ),
    ),
  );
  if (ok != true || preview == null) return;
  await st.applyImport(preview!);
  if (context.mounted) toast(context, 'Dados restaurados da cópia.');
}
