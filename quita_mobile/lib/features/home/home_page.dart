import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../debts/debt_detail_page.dart';
import '../debts/debt_form_page.dart';
import '../money/money_page.dart';
import '../plan/planning_pages.dart';
import '../more/alerts_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final shell = ShellScope.of(context);
    final now = st.now;
    final hide = st.privacy;
    final open = st.openDebts;
    final sim = st.sim;
    final prog = st.progress;
    final alerts = st.alertList.where((a) => a.level != AlertLevel.info).toList();
    final firstId = sim.firstMonth == null ? null : (open.isEmpty ? null : st.sim.firstMonth!.payments.entries.where((e) => e.value > 0).map((e) => e.key).firstOrNull);
    final focus = firstId == null ? null : st.debtById(firstId);
    final greeting = st.name.isEmpty ? 'Olá!' : 'Olá, ${st.name.split(' ').first}';

    return QPage(
      header: const QuitaAppBar(),
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (st.demo) const StatusChip('Dados de exemplo', tone: ChipTone.warn, icon: 'alerta') else const StatusChip('Seus dados, neste aparelho', tone: ChipTone.ok, icon: 'escudo'),
            Text('${weekdaysFull[now.weekday - 1]}, ${now.day} de ${monthsFull[now.month - 1]}', style: context.t.bodyMedium),
          ]),
          const SizedBox(height: 8),
          Semantics(header: true, child: Text(greeting, style: context.t.headlineMedium)),
          const SizedBox(height: 4),
          Text(open.isNotEmpty ? 'Vamos em frente! Sua jornada para quitar as dívidas continua.' : st.debts.isNotEmpty ? 'Você zerou as dívidas. Agora é cuidar do que vem depois.' : 'Seu espaço para organizar o mês e começar a quitar.', style: context.t.bodyLarge?.copyWith(color: q.text.withValues(alpha: .85))),
        ]),

        // Dinheiro disponível do orçamento (não é saldo bancário)
        QuitaHeroCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MoneyText(st.budget.available, hidden: hide, style: context.t.displaySmall?.copyWith(color: QColors.text)),
                Row(children: [
                  const Flexible(child: Text('Disponível no orçamento', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Color(0xFFCFE0D6)))),
                  IconButton(
                    tooltip: hide ? 'Mostrar valores' : 'Ocultar valores',
                    onPressed: st.togglePrivacy,
                    icon: QIcon(hide ? 'cadeado' : 'visibilidade', size: 22, color: QColors.accent),
                  ),
                ]),
                const Text('Renda menos essenciais e reserva. Não é saldo bancário.', style: TextStyle(fontSize: 12, color: Color(0xFFABC0B6))),
              ]),
            ),
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: 'Nova dívida',
              excludeSemantics: true,
              child: Material(
                color: QColors.accent,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => shell.push(const DebtFormPage()),
                  child: const SizedBox(
                    width: 96,
                    height: 92,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      QIcon('adicionar', size: 28, color: QColors.background),
                      SizedBox(height: 4),
                      Text('Nova\ndívida', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, height: 1.15, color: QColors.background)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),

        _MyMoneyToday(onTap: () => shell.push(const MoneyPage())),

        if (st.debts.isNotEmpty) ...[
          QCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Progresso para a liberdade', style: context.t.titleLarge?.copyWith(fontSize: 20)),
                  const SizedBox(height: 6),
                  Text(prog == null ? 'Registre o primeiro pagamento para acompanhar o progresso real.' : 'Você já abateu ${prog.round()}% do total das suas dívidas. Continue assim!', style: context.t.bodyMedium),
                  const SizedBox(height: 12),
                  QProgressBar(value: (prog ?? 0) / 100, label: 'Progresso de quitação'),
                ]),
              ),
              const SizedBox(width: 14),
              ProgressRing(percent: prog),
            ]),
          ),
          Row(children: [
            Expanded(child: _Tile(icon: 'dividas', label: 'Total inicial', cents: st.totalOpen + st.paidTotal, hide: hide)),
            const SizedBox(width: 10),
            Expanded(child: _Tile(icon: 'check', label: 'Pago', cents: st.paidTotal, hide: hide, color: q.okInk)),
            const SizedBox(width: 10),
            Expanded(child: _Tile(icon: 'plano', label: 'Falta', cents: st.totalOpen, hide: hide, color: q.warnInk)),
          ]),
        ],


        HealthCard(onTap: () => shell.push(const HealthPage())),

        if (alerts.isNotEmpty) _AlertCard(alert: alerts.first, more: alerts.length - 1, onMore: () => shell.push(const AlertsPage())),
        if (focus != null)
          QCard(
            onTap: () => shell.push(DebtDetailPage(debtId: focus.id)),
            borderColor: QColors.gold.withValues(alpha: .55),
            child: Row(children: [
              const IconTile('cartao', size: 52, color: QColors.purple),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Foco do mês${st.demo ? ' · exemplo' : ''}', style: context.t.bodySmall),
                  Text(focus.name, style: context.t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  if (focus.dueDay != null) StatusChip(_dueText(nextDue(focus.dueDay!, now).days), tone: st.statusOf(focus) == DebtStatus.late ? ChipTone.danger : ChipTone.neutral, icon: 'calendario'),
                ]),
              ),
              MoneyText(sim.firstMonth!.payments[focus.id] ?? focus.minimum, hidden: hide, style: context.t.titleMedium?.copyWith(fontSize: 18)),
              QIcon('avancar', size: 20, color: q.muted),
            ]),
          ),

        QCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [QIcon('orcamento', size: 22, color: q.accentInk), const SizedBox(width: 8), Expanded(child: Text('Visão do mês', style: context.t.titleMedium)), TextButton(onPressed: () => shell.goTab(QTab.budget), child: const Text('Ajustar'))]),
            const SizedBox(height: 8),
            _MonthView(st.budget, hide),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: st.budget.margin < 0 ? q.dangerBg : q.okBg, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(child: Text(st.budget.margin < 0 ? 'O plano passa da renda em' : 'Margem do mês', style: TextStyle(fontWeight: FontWeight.w600, color: st.budget.margin < 0 ? q.dangerInk : q.okInk))),
                MoneyText(st.budget.margin.abs(), hidden: hide, style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, fontSize: 18, color: st.budget.margin < 0 ? q.dangerInk : q.okInk)),
              ]),
            ),
          ]),
        ),

        if (open.isNotEmpty)
          SizedBox(
            height: 58,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: QColors.accent, foregroundColor: QColors.background, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              onPressed: () => shell.goTab(QTab.plan),
              child: const Row(children: [QIcon('plano', size: 22, color: QColors.background), SizedBox(width: 10), Expanded(child: Text('Ver meu plano de quitação', style: TextStyle(fontSize: 16))), QIcon('avancar', size: 22, color: QColors.background)]),
            ),
          ),

        if (st.debts.isEmpty)
          EmptyState(icon: 'dividas', title: 'Cadastre a primeira dívida', text: 'Uma de cada vez, sem pressa. O plano aparece sozinho.', action: 'Cadastrar dívida', onAction: () => shell.push(const DebtFormPage())),

        Text('Estimativas com os valores informados. Não incluem multas, seguros nem novos gastos.', style: context.t.bodySmall),
      ],
    );
  }

  static String _dueText(int d) => d == 0 ? 'Vence hoje' : d == 1 ? 'Vence amanhã' : 'Vence em $d dias';
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.cents, required this.hide, this.color});
  final String icon, label;
  final int cents;
  final bool hide;
  final Color? color;
  @override
  Widget build(BuildContext context) => QCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          QIcon(icon, size: 22, color: color ?? context.q.text),
          const SizedBox(height: 8),
          Text(label, style: context.t.labelMedium),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MoneyText(cents, hidden: hide, style: context.t.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w800))),
        ]),
      );
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, this.more = 0, this.onMore});
  final QuitaAlert alert;
  final int more;
  final VoidCallback? onMore;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final danger = alert.level == AlertLevel.danger;
    final fg = danger ? q.dangerInk : q.warnInk, bg = danger ? q.dangerBg : q.warnBg;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: fg.withValues(alpha: .35))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          QIcon('alerta', size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(alert.title, style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, color: fg)),
              const SizedBox(height: 2),
              Text(alert.text, style: TextStyle(fontFamily: 'PlusJakartaSans', color: fg, fontSize: 13.5)),
              Wrap(spacing: 16, children: [
                if (alert.action != null) TextButton(style: TextButton.styleFrom(foregroundColor: fg, padding: EdgeInsets.zero), onPressed: () => runAlertAction(context, alert), child: Text(alert.actionLabel ?? 'Ver')),
                if (more > 0) TextButton(style: TextButton.styleFrom(foregroundColor: fg, padding: EdgeInsets.zero), onPressed: onMore, child: Text(more == 1 ? 'Mais 1 aviso' : 'Mais $more avisos')),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Renda, essenciais, plano e reserva: legenda com valores e barras proporcionais.
class _MonthView extends StatelessWidget {
  const _MonthView(this.b, this.hide);
  final Budget b;
  final bool hide;
  @override
  Widget build(BuildContext context) {
    final rows = [('Renda', b.income, QColors.primary), ('Essenciais', b.expenses, QColors.error), ('Plano dívidas', b.plan, QColors.gold), ('Reserva', b.reserve, QColors.info)];
    final max = rows.fold(1, (a, r) => r.$2 > a ? r.$2 : a);
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: r.$3, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            SizedBox(width: 110, child: Text(r.$1, style: context.t.bodyMedium?.copyWith(color: context.q.text))),
            Expanded(child: QProgressBar(value: r.$2 / max, color: r.$3, height: 12, label: r.$1)),
            const SizedBox(width: 10),
            SizedBox(width: 104, child: MoneyText(r.$2, hidden: hide, textAlign: TextAlign.right, style: context.t.labelLarge)),
          ]),
        ),
    ]);
  }
}

/// Meu dinheiro hoje: saldo conhecido, comprometido até o próximo recebimento e o disponível estimado.
/// Sem saldo informado, convida a informar (o disponível do orçamento, acima, continua sendo o planejado).
class _MyMoneyToday extends StatelessWidget {
  const _MyMoneyToday({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final o = st.cashOutlook;
    final hide = st.privacy;
    String m(int c) => hide ? r'R$ ••••' : brl(c);
    if (!o.hasBalance) {
      return QCard(
        onTap: onTap,
        child: Row(children: [
          const IconTile('carteira', size: 46, color: QColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Quanto posso gastar?', style: context.t.titleSmall),
              Text('Informe quanto tem nas contas para ver o que sobra até o próximo recebimento.', style: context.t.bodySmall),
            ]),
          ),
          const QIcon('avancar', size: 20),
        ]),
      );
    }
    final bad = o.available < 0;
    return QCard(
      onTap: onTap,
      borderColor: bad ? q.dangerInk.withValues(alpha: .6) : QColors.primary.withValues(alpha: .45),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Meu dinheiro hoje', style: context.t.titleMedium)),
          const QIcon('avancar', size: 20),
        ]),
        const SizedBox(height: 6),
        KeyValueRow(o.estimated ? 'Saldo nas contas (estimado)' : 'Saldo nas contas', m(o.known)),
        KeyValueRow('Comprometido até ${o.next == null ? 'o fim do mês' : dayMonth(o.next!.date)}', '− ${m(o.committed)}'),
        KeyValueRow(bad ? 'Pode faltar' : 'Disponível para gastar', m(o.available.abs()), strong: true, color: bad ? q.dangerInk : q.okInk),
        if (o.perDay != null) Text('Cerca de ${m(o.perDay!)} por dia até ${untilLabel(o)}.', style: context.t.bodySmall),
        if (o.commitments.any((c) => c.overdue)) Text('Há contas vencidas sem confirmação. Se já pagou, confirme para o cálculo ficar certo.', style: context.t.bodySmall?.copyWith(color: q.warnInk)),
      ]),
    );
  }
}

