import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/engine.dart';
import '../../domain/model.dart';
import '../../domain/planning.dart';
import '../../shared/chart.dart';
import '../../shared/widgets.dart';
import '../budget/budget_page.dart';
import '../debts/debt_detail_page.dart';
import '../debts/debt_form_page.dart';
import 'planning_pages.dart';

/// Bola de neve, avalanche ou inteligente com a mesma base, valor mensal, gráfico, ordem dos marcos e hipóteses.
class PlanPage extends StatelessWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    if (st.openDebts.isEmpty) {
      return QPage(header: const QuitaAppBar(), children: [
        const PageTitle('Meu plano', subtitle: 'Compare caminhos e entenda por que cada dívida vem primeiro.', icon: 'plano'),
        EmptyState(icon: 'plano', title: 'O plano começa com uma dívida', text: 'Cadastre pelo menos uma dívida para comparar as estratégias.', action: 'Cadastrar dívida', onAction: () => shell.push(const DebtFormPage())),
        const _PlanningLinks(),
      ]);
    }
    final sims = {for (final m in Method.values) m: st.simFor(m)};
    final cur = sims[st.method]!;
    final ranks = st.smartRanks;
    final ordered = order(st.engineDebts, st.method);
    final unknown = st.openDebts.where((d) => d.rate == null).length;
    String months(SimResult r) => r.ok ? (r.months == 0 ? 'Agora' : '${r.months} ${r.months == 1 ? 'mês' : 'meses'}') : 'Sem previsão';
    final okSims = sims.entries.where((e) => e.value.ok).toList();
    final cheapest = okSims.isEmpty ? null : okSims.reduce((a, b) => b.value.interest < a.value.interest ? b : a);
    final spread = okSims.isEmpty ? 0 : okSims.map((e) => e.value.interest).reduce(math.max) - cheapest!.value.interest;

    Widget mark(Method m) => Semantics(
          label: st.method == m ? 'Estratégia em uso' : 'Não selecionada',
          excludeSemantics: true,
          child: st.method == m
              ? Container(width: 28, height: 28, decoration: BoxDecoration(color: QColors.primary.withValues(alpha: .2), shape: BoxShape.circle), alignment: Alignment.center, child: QIcon('check', size: 18, color: q.accentInk))
              : Container(width: 28, height: 28, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: q.muted, width: 2))),
        );

    return QPage(header: const QuitaAppBar(), children: [
      const PageTitle('Meu plano', subtitle: 'Escolha a melhor estratégia para quitar suas dívidas. Três caminhos, mesma base.', icon: 'plano'),
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: q.stroke)),
        child: Row(children: [
          for (final m in Method.values)
            Expanded(
              child: Semantics(
                selected: st.method == m,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => st.setMethod(m),
                  child: AnimatedContainer(
                    duration: QMotion.fast,
                    height: 48,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(color: st.method == m ? q.ctaBg : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(methodLabel(m), style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 15, color: st.method == m ? q.ctaInk : q.text))),
                  ),
                ),
              ),
            ),
        ]),
      ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final m in [Method.snow, Method.avalanche]) ...[
          if (m == Method.avalanche) const SizedBox(width: 10),
          Expanded(
            child: QCard(
              onTap: () => st.setMethod(m),
              borderColor: st.method == m ? QColors.primary : null,
              child: Column(children: [
                IconTile(m == Method.snow ? 'floco' : 'avalanche', size: 48, color: m == Method.snow ? null : QColors.purple),
                const SizedBox(height: 8),
                Text(methodLabel(m), style: context.t.titleSmall, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text(methodHint(m), style: context.t.bodySmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(months(sims[m]!), style: context.t.titleLarge),
                Text(hide ? 'juros ••••' : '${brl(sims[m]!.interest)} em juros', style: context.t.bodySmall, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                mark(m),
              ]),
            ),
          ),
        ],
      ]),
      QCard(
        onTap: () => st.setMethod(Method.smart),
        borderColor: st.method == Method.smart ? QColors.primary : null,
        child: Row(children: [
          const IconTile('ia', size: 48, color: QColors.gold),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(methodLabel(Method.smart), style: context.t.titleSmall),
              Text(methodHint(Method.smart), style: context.t.bodySmall),
              const SizedBox(height: 4),
              Text('${months(sims[Method.smart]!)} · ${hide ? 'juros ••••' : '${brl(sims[Method.smart]!.interest)} em juros'}', style: context.t.titleSmall),
            ]),
          ),
          const SizedBox(width: 8),
          mark(Method.smart),
        ]),
      ),
      QCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          QIcon('ia', size: 22, color: q.accentInk),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              okSims.length < sims.length
                  ? 'Com este valor mensal, os juros crescem mais que o pagamento em pelo menos uma estratégia. Aumente o valor ou negocie as condições.'
                  : spread == 0
                      ? 'As três custam o mesmo nestes dados. Escolha a que mais ajuda você a manter o ritmo.'
                      : '${methodLabel(cheapest!.key)} é a mais barata: ${hide ? 'menos juros' : '${brl(spread)} a menos em juros que a mais cara'}. '
                          'A inteligente põe na frente o saldo que cresce, descontos e vitórias rápidas, mesmo quando custa um pouco mais; a bola de neve dá vitórias mais cedo.',
              style: context.t.bodyMedium?.copyWith(color: q.text),
            ),
          ),
        ]),
      ),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text('Seu plano atual', style: context.t.titleMedium)), TextButton(onPressed: () => showBudgetSheet(context), child: const Text('Editar'))]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _Kpi(icon: 'calendario', label: 'Tempo estimado', value: months(cur))),
            const SizedBox(width: 10),
            Expanded(child: _Kpi(icon: 'carteira', label: 'Juros estimados', value: !cur.ok ? '—' : hide ? '••••' : brl(cur.interest), gold: true)),
          ]),
          const SizedBox(height: 8),
          Text('Valor mensal do plano: ${hide ? r'R$ ••••' : brl(st.budget.plan)}. Parcelas somam ${hide ? r'R$ ••••' : brl(st.minimums)}.', style: context.t.bodySmall),
          if (!cur.ok) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Plano inviável no período calculado: o pagamento mensal não cobre os juros e parcelas. Revise o orçamento ou negocie. Nenhuma data é prometida.', style: TextStyle(fontFamily: 'PlusJakartaSans', color: q.dangerInk))),
          const SizedBox(height: 12),
          FinancialChart(now: st.now, hidden: hide, series: [ChartSeries('Saldo projetado', cur.points, q.ring)]),
          if (ordered.isNotEmpty) ...[
            const SizedBox(height: 4),
            QCard(
              onTap: () => ShellScope.of(context).push(DebtDetailPage(debtId: ordered.first.id)),
              color: QColors.primary.withValues(alpha: .10),
              borderColor: QColors.primary.withValues(alpha: .4),
              child: Row(children: [
                const IconTile('conquista', size: 44, color: QColors.gold),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Primeira dívida a pagar', style: context.t.bodySmall), Text(ordered.first.name, style: context.t.titleSmall)])),
                MoneyText(cur.firstMonth?.payments[ordered.first.id] ?? ordered.first.minimum, hidden: hide, style: context.t.titleSmall),
                QIcon('avancar', size: 18, color: q.muted),
              ]),
            ),
          ],
        ]),
      ),
      const _PlanningLinks(),
      const SectionTitle('Ordem dos marcos'),
      QCard(
        child: Column(children: [
          for (var i = 0; i < ordered.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(color: i == 0 ? q.ctaBg : q.raised, shape: BoxShape.circle), child: Text('${i + 1}', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, color: i == 0 ? q.ctaInk : q.text))),
                const SizedBox(width: 12),
                Expanded(
                  child: Builder(builder: (_) {
                    final ev = cur.events.where((e) => e.id == ordered[i].id).firstOrNull;
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ordered[i].name + (ordered[i].essential ? ' · essencial' : ''), style: context.t.titleSmall),
                      Text(ev == null ? 'Sem previsão no período calculado' : 'Quitação estimada em ${endLabel(ev.month, st.now)} · libera ${hide ? '••••' : brl(ordered[i].minimum)} por mês', style: context.t.bodySmall),
                      if (st.debtById(ordered[i].id) case final d? when !hide)
                        Padding(padding: const EdgeInsets.only(top: 2), child: Text(orderReason(d, st.method, ranks), style: context.t.bodySmall?.copyWith(color: q.text))),
                    ]);
                  }),
                ),
              ]),
            ),
        ]),
      ),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Por que esta ordem e o que a projeção supõe', style: context.t.titleSmall),
          const SizedBox(height: 6),
          Text(
            '${switch (st.method) {
              Method.snow => 'Na bola de neve o menor saldo vem primeiro; quando ele acaba, a parcela liberada passa para a próxima.',
              Method.avalanche => 'Na avalanche a maior taxa vem primeiro, para reduzir o custo dos juros.',
              Method.smart => 'Na inteligente, as parcelas de todas as dívidas são pagas primeiro (as atrasadas aparecem marcadas). O extra vai para as que crescem porque a parcela não cobre os juros, as que têm proposta à vista com 30% de desconto ou mais, as que acabam em até 2 meses com a sobra do plano, as com juros de 5% ao mês ou mais e, por fim, as demais pela taxa. Ela existe só no app; a versão web tem bola de neve e avalanche.',
            }} '
            'Dívidas marcadas como essenciais vêm antes em todas. A cada mês aplicamos a taxa informada ao saldo, pagamos as parcelas e levamos o restante à primeira prioridade, em centavos. '
            'Não incluímos multas, seguros, impostos, contagem por dias corridos nem novos gastos. A taxa cadastrada pode não ser o custo efetivo total.'
            '${unknown > 0 ? ' $unknown ${unknown == 1 ? 'dívida está' : 'dívidas estão'} sem taxa: entram como 0% num cenário otimista, sinalizado.' : ''} '
            '${st.demo ? 'Dados de exemplo, não confirmados.' : 'Confiança: ${st.openDebts.every((d) => d.confirmedAt != null) && unknown == 0 ? 'saldos confirmados e taxas informadas' : 'há saldos sem confirmação ou taxas faltando'}.'} Motor $engineVersion.',
            style: context.t.bodySmall,
          ),
        ]),
      ),
    ]);
  }
}

/// Plano do salário, previsão e saúde financeira, a partir da aba Plano.
class _PlanningLinks extends StatelessWidget {
  const _PlanningLinks();
  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    return QCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        ActionRow(icon: 'carteira', title: 'Plano do salário', subtitle: 'Para onde vai cada parte da renda; confirme o que recebeu.', onTap: () => shell.push(const SalaryPage())),
        ActionRow(icon: 'calendario', title: 'Previsão', subtitle: '7 dias, 30 dias, 3 e 12 meses, com o que é real e o que é estimado.', onTap: () => shell.push(const ForecastPage())),
        ActionRow(icon: 'energia', title: 'Saúde financeira', subtitle: 'Como você está e o que ainda precisa de atenção.', onTap: () => shell.push(const HealthPage())),
      ]),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.icon, required this.label, required this.value, this.gold = false});
  final String icon, label, value;
  final bool gold;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.q.raised.withValues(alpha: .5), borderRadius: BorderRadius.circular(16), border: Border.all(color: context.q.stroke)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile(icon, size: 36, color: gold ? QColors.gold : null),
          const SizedBox(height: 8),
          Text(label, style: context.t.labelMedium),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: context.t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        ]),
      );
}
