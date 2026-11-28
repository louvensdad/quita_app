import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../../domain/ledger.dart';
import '../budget/budget_page.dart';
import '../budget/entries_page.dart';
import '../budget/recurring_page.dart';
import '../money/money_page.dart';
import '../save/save_page.dart';
import '../debts/debt_detail_page.dart';

/// Avisos calculados neste aparelho. A pessoa escolhe quais receber; "Entendi" esconde até os números mudarem.
class AlertsPage extends StatelessWidget {
  const AlertsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final list = st.alertList;
    final hidden = st.allAlerts.length - list.length;
    final q = context.q;
    Color tone(AlertLevel l) => l == AlertLevel.danger ? q.dangerInk : l == AlertLevel.warn ? q.warnInk : QColors.primary;
    return QPage(header: const SubHeader('Avisos', subtitle: 'Calculados neste aparelho a partir dos seus dados.'), children: [
      if (list.isEmpty) const EmptyState(icon: 'notificacoes', title: 'Nenhum aviso agora', text: 'Quando um vencimento se aproximar, um gasto acelerar ou o dinheiro ficar curto, ele aparece aqui.'),
      for (final a in list)
        QCard(
          borderColor: a.level == AlertLevel.danger ? q.dangerInk.withValues(alpha: .5) : null,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconTile(a.level == AlertLevel.info ? 'notificacoes' : 'alerta', size: 40, color: tone(a.level)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${alertLevelLabel(a.level)} · ${alertGroupLabel(a.group).toLowerCase()}', style: context.t.labelSmall?.copyWith(color: tone(a.level), fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(a.title, style: context.t.titleSmall),
                const SizedBox(height: 2),
                Text(st.privacy ? 'Desligue o modo discreto para ver os valores deste aviso.' : a.text, style: context.t.bodyMedium),
                Wrap(spacing: 4, children: [
                  if (a.action != null) TextButton(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)), onPressed: () => runAlertAction(context, a), child: Text(a.actionLabel ?? 'Ver')),
                  TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4), foregroundColor: q.muted),
                    onPressed: () async {
                      await st.dismissAlert(a);
                      if (context.mounted) toast(context, 'Aviso guardado. Ele volta se os números mudarem.');
                    },
                    child: const Text('Entendi'),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      if (hidden > 0)
        Text('$hidden ${hidden == 1 ? 'aviso está escondido' : 'avisos estão escondidos'} pelas suas escolhas ou porque você marcou "Entendi".', style: context.t.bodySmall),
      SecondaryButton('Escolher quais avisos receber', icon: 'configuracoes', onPressed: () => shell.push(const AlertSettingsPage())),
      Text('Para receber lembretes de vencimento no celular, ligue em Calendário. Os valores ficam fora da notificação, a não ser que você escolha mostrar.', style: context.t.bodySmall),
    ]);
  }
}

/// Quais assuntos e níveis de aviso mostrar, e se o aviso importante vira notificação.
class AlertSettingsPage extends StatelessWidget {
  const AlertSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = st.alertPrefs;
    return QPage(waves: false, header: const SubHeader('Quais avisos receber', subtitle: 'Avisos repetidos não aparecem de novo sem informação nova.'), children: [
      const SectionTitle('Nível'),
      QSegmented<AlertLevel>(
        options: const [(AlertLevel.info, 'Todos'), (AlertLevel.warn, 'Atenção e importantes'), (AlertLevel.danger, 'Só importantes')],
        value: p.minLevel,
        onChanged: st.setAlertMinLevel,
      ),
      Text('Importante: pode faltar dinheiro para algo essencial. Atenção: risco de passar do orçamento. Informativo: acompanhamento dos gastos.', style: context.t.bodySmall),
      const SectionTitle('Assuntos'),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final g in AlertGroup.values)
            SwitchListTile(title: Text(alertGroupLabel(g)), value: !p.off.contains(g), onChanged: (v) => st.setAlertGroup(g, v)),
        ]),
      ),
      const SectionTitle('No celular'),
      QCard(
        padding: EdgeInsets.zero,
        child: SwitchListTile(
          title: const Text('Notificar quando puder faltar dinheiro'),
          subtitle: Text(st.reminders.enabled
              ? 'Uma vez para cada situação, sem valores na notificação.'
              : 'Precisa dos lembretes ligados em Calendário (é a mesma permissão do Android).'),
          value: p.pushImportant,
          onChanged: st.setPushImportant,
        ),
      ),
      if (p.dismissed.isNotEmpty)
        SecondaryButton('Mostrar de novo os avisos marcados como "Entendi"', onPressed: () async {
          await st.restoreDismissed();
          if (context.mounted) toast(context, 'Os avisos voltaram.');
        }),
    ]);
  }
}

void runAlertAction(BuildContext context, QuitaAlert a) {
  final shell = ShellScope.of(context);
  final st = AppScope.read(context);
  final act = a.action ?? '';
  if (act.startsWith('debt:')) {
    shell.push(DebtDetailPage(debtId: int.parse(act.substring(5))));
  } else if (act == 'budget') {
    showBudgetSheet(context);
  } else if (act == 'plan') {
    shell.goTab(QTab.plan);
  } else if (act == 'debts') {
    shell.goTab(QTab.debts);
  } else if (act == 'money') {
    shell.push(const MoneyPage());
  } else if (act.startsWith('category:')) {
    shell.push(EntriesPage(month: st.currentMonth, categoryId: act.substring(9)));
  } else if (act == 'recurring') {
    shell.push(const RecurringPage());
  } else if (act == 'entries') {
    shell.push(EntriesPage(month: addMonths(st.currentMonth, 1)));
  } else if (act.startsWith('goal:')) {
    shell.push(GoalDetailPage(goalId: int.parse(act.substring(5))));
  } else if (act == 'budget-tab') {
    shell.goTab(QTab.budget);
  }
}
