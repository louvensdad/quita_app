import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../domain/planning.dart';
import '../../shared/widgets.dart';
import '../budget/entry_form_page.dart' show monthTitle;
import '../money/money_page.dart';

Color certaintyColor(BuildContext context, Certainty c) => switch (c) {
      Certainty.real => context.q.okInk,
      Certainty.confirmed => context.q.accentInk,
      Certainty.planned => QColors.info,
      Certainty.estimated => context.q.warnInk,
    };

/// Selo pequeno que diz se o valor é real, confirmado, previsto ou estimado.
class CertaintyTag extends StatelessWidget {
  const CertaintyTag(this.c, {super.key});
  final Certainty c;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: certaintyColor(context, c).withValues(alpha: .6))),
        child: Text(certaintyLabel(c), style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 11, fontWeight: FontWeight.w700, color: certaintyColor(context, c))),
      );
}

/// Valor alinhado à direita que encolhe em vez de estourar a linha.
Widget _amount(BuildContext context, String text, TextStyle? style) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(text, style: style, maxLines: 1));

// ───────── antes e depois ─────────

/// Antes e depois de mudar o orçamento. Mostra o que muda nas dívidas e nas metas, sem mexer em pagamentos registrados.
class ReplanCard extends StatelessWidget {
  const ReplanCard({super.key, required this.before, required this.after, this.onUsePlan});
  final Budget before, after;
  final ValueChanged<int>? onUsePlan;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final r = compareBudgets(st.planInputs, before, after);
    if (!r.changed && r.notes.isEmpty) return const SizedBox.shrink();
    return QCard(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Antes e depois', style: context.t.titleSmall),
        const SizedBox(height: 6),
        for (final x in r.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 4, child: Text(x.label, style: context.t.bodySmall)),
              Expanded(flex: 3, child: Text(x.before, style: context.t.bodySmall, textAlign: TextAlign.end)),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('→')),
              Expanded(
                flex: 3,
                child: Text(x.after,
                    textAlign: TextAlign.end,
                    style: context.t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: x.worse ? q.dangerInk : x.better ? q.okInk : q.text)),
              ),
            ]),
          ),
        for (final n in r.notes) Padding(padding: const EdgeInsets.only(top: 6), child: Text(n, style: context.t.bodySmall?.copyWith(color: q.warnInk))),
        if (r.suggestedPlan != null && r.suggestedPlan != after.plan) ...[
          const SizedBox(height: 6),
          Text(r.suggestedWhy!, style: context.t.bodySmall),
          if (onUsePlan != null)
            Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => onUsePlan!(r.suggestedPlan!), child: Text('Usar ${brl(r.suggestedPlan!)} no plano'))),
        ],
        Text('Pagamentos já registrados não mudam. Só as projeções.', style: context.t.bodySmall),
      ]),
    );
  }
}

// ───────── próximo salário ─────────

/// Planejar o salário antes de receber, confirmar o recebido e ver como o plano se ajusta à diferença.
class SalaryPage extends StatefulWidget {
  const SalaryPage({super.key});
  @override
  State<SalaryPage> createState() => _SalaryPageState();
}

class _SalaryPageState extends State<SalaryPage> {
  int offset = 0; // 0 este mês, 1 próximo

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String v(int c) => hide ? r'R$ ••••' : brl(c);
    final month = addMonths(st.currentMonth, offset);
    final s = salaryPlan(st.planInputs, month);
    final pendingIncome = pendingIn(st.ledger, month).where((o) => o.recurring.kind == EntryKind.income && !o.date.isAfter(st.now)).toList();
    final usesReceived = s.received > 0;
    return QPage(waves: false, header: const SubHeader('Plano do salário', subtitle: 'Distribua a renda antes de receber.'), children: [
      QSegmented<int>(options: const [(0, 'Este mês'), (1, 'Próximo mês')], value: offset, onChanged: (x) => setState(() => offset = x)),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(monthTitle(month), style: context.t.titleMedium),
          const SizedBox(height: 8),
          Row(children: [Expanded(flex: 3, child: Text('Renda prevista', style: context.t.bodyMedium)), const CertaintyTag(Certainty.planned), const SizedBox(width: 8), Flexible(flex: 2, child: _amount(context, v(s.expected), context.t.titleSmall))]),
          if (usesReceived) ...[
            const SizedBox(height: 4),
            Row(children: [Expanded(flex: 3, child: Text('Recebido até agora', style: context.t.bodyMedium)), const CertaintyTag(Certainty.real), const SizedBox(width: 8), Flexible(flex: 2, child: _amount(context, v(s.received), context.t.titleSmall))]),
            if (s.pending > 0) KeyValueRow('Ainda a receber no mês', v(s.pending)),
            if (s.difference != 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s.difference < 0
                      ? 'Você recebeu ${v(-s.difference)} a menos que o previsto. O plano abaixo já tirou essa diferença do livre e, se precisou, do pagamento extra, das metas e do dia a dia.'
                      : 'Você recebeu ${v(s.difference)} a mais que o previsto. A diferença ficou no livre: você decide se vai para dívidas ou metas.',
                  style: context.t.bodySmall?.copyWith(color: s.difference < 0 ? q.warnInk : q.okInk),
                ),
              ),
          ],
          if (s.fromBudget) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Sem receitas recorrentes cadastradas: a renda prevista vem do orçamento.', style: context.t.bodySmall)),
        ]),
      ),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Destino', style: context.t.labelLarge)),
            Text(usesReceived && s.difference != 0 ? 'Previsto → ajustado' : 'Valor', style: context.t.labelLarge),
          ]),
          const Divider(),
          for (final x in s.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(flex: 3, child: Text(x.label, style: x.kind == SalaryKind.free ? context.t.titleSmall : context.t.bodyMedium)),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (usesReceived && x.adjusted != x.planned) _amount(context, v(x.planned), context.t.bodySmall?.copyWith(decoration: TextDecoration.lineThrough)),
                    _amount(context, v(usesReceived ? x.adjusted : x.planned), (x.kind == SalaryKind.free ? context.t.titleSmall : context.t.bodyMedium)?.copyWith(fontWeight: FontWeight.w700, color: x.adjusted < 0 ? q.dangerInk : null)),
                  ]),
                ),
              ]),
            ),
          if (s.overPlanned > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Os destinos somam ${v(s.overPlanned)} a mais que a renda prevista. O Quita reduziu o pagamento extra, as metas e o dia a dia, nessa ordem, para caber.', style: context.t.bodySmall?.copyWith(color: q.warnInk)),
            ),
          if (s.shortfall > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Mesmo cortando o que dá, faltam ${v(s.shortfall)} para as contas fixas e as parcelas. Veja o que dá para negociar ou adiar.', style: context.t.bodySmall?.copyWith(color: q.dangerInk)),
            ),
          if (s.receipts > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Você recebe ${s.receipts} vezes neste mês. Separe cerca de ${v(s.perReceiptFixed)} de cada recebimento para as contas fixas e as parcelas.', style: context.t.bodySmall),
            ),
          const SizedBox(height: 6),
          Text('Fixas e reserva vêm dos recorrentes e das metas; o dia a dia, dos limites ou da média dos últimos meses; dívidas, das parcelas e do valor do plano.', style: context.t.bodySmall),
        ]),
      ),
      if (pendingIncome.isNotEmpty) ...[
        const SectionTitle('Recebeu?'),
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final o in pendingIncome)
              ActionRow(
                icon: 'carteira',
                title: 'Confirmar ${o.recurring.description}',
                subtitle: 'Previsto: ${v(o.recurring.amount)} em ${o.date.day.toString().padLeft(2, '0')}/${o.date.month.toString().padLeft(2, '0')}',
                onTap: () => _confirm(context, o),
              ),
          ]),
        ),
      ],
      Text('Nada aqui move dinheiro. O plano mostra para onde vai cada parte; você decide.', style: context.t.bodySmall),
    ]);
  }

  Future<void> _confirm(BuildContext context, Occurrence o) async {
    final st = AppScope.read(context);
    final amount = TextEditingController(text: centsToInput(o.recurring.amount));
    final form = GlobalKey<FormState>();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: ListView(shrinkWrap: true, children: [
            Text('Quanto você recebeu?', style: ctx.t.titleLarge),
            const SizedBox(height: 4),
            Text('${o.recurring.description}: previsto ${brl(o.recurring.amount)}. Informe o valor que caiu na conta.', style: ctx.t.bodyMedium),
            const SizedBox(height: 14),
            FormMoneyField(controller: amount, label: 'Valor recebido', allowZero: false),
            const SizedBox(height: 14),
            PrimaryButton('Confirmar recebimento', icon: 'check', onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            }),
          ]),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final v = parseCents(amount.text)!;
    final (_, err) = await st.confirmRecurring(o.recurring, amount: v, date: isoDate(o.date));
    if (!context.mounted) return;
    toast(context, err ?? (v == o.recurring.amount ? 'Recebimento confirmado.' : 'Recebimento confirmado: ${brl((v - o.recurring.amount).abs())} ${v < o.recurring.amount ? 'a menos' : 'a mais'} que o previsto. O plano foi ajustado.'));
  }
}

// ───────── previsão ─────────

/// Previsão de 7 dias a 12 meses. Cada valor diz se é real, confirmado, previsto ou estimado.
class ForecastPage extends StatefulWidget {
  const ForecastPage({super.key});
  @override
  State<ForecastPage> createState() => _ForecastPageState();
}

class _ForecastPageState extends State<ForecastPage> {
  int window = 7;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = st.planInputs;
    return QPage(waves: false, header: const SubHeader('Previsão', subtitle: 'O que pode acontecer nos próximos meses.'), children: [
      QSegmented<int>(options: const [(7, '7 dias'), (30, '30 dias'), (3, '3 meses'), (12, '12 meses')], value: window, onChanged: (x) => setState(() => window = x)),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final c in Certainty.values) CertaintyTag(c)]),
      Text('Real: saldo informado. Confirmado: parcela com valor certo. Previsto: recorrentes e plano cadastrados. Estimado: médias e limites. Nada previsto é garantido.', style: context.t.bodySmall),
      if (window == 7 || window == 30) ..._window(context, windowForecast(p, window)) else ..._months(context, monthsForecast(p, window)),
    ]);
  }

  List<Widget> _window(BuildContext context, WindowForecast f) {
    final st = AppScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String v(int c) => hide ? r'R$ ••••' : brl(c);
    String day(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    return [
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (f.start != null) Row(children: [Expanded(flex: 3, child: Text('Saldo nas contas hoje', style: context.t.bodyMedium)), const CertaintyTag(Certainty.real), const SizedBox(width: 8), Flexible(flex: 2, child: _amount(context, v(f.start!), context.t.titleSmall))]),
          KeyValueRow('Entradas previstas', v(f.inflow), color: q.okInk),
          KeyValueRow('Saídas', v(f.outflow)),
          if (f.end != null) KeyValueRow('Saldo projetado em ${f.days} dias', v(f.end!), strong: true, color: f.end! < 0 ? q.dangerInk : null),
          const SizedBox(height: 6),
          if (f.start == null)
            Row(children: [
              Expanded(child: Text('Informe o saldo das contas para ver o saldo projetado.', style: context.t.bodySmall)),
              TextButton(onPressed: () => ShellScope.of(context).push(const MoneyPage()), child: const Text('Informar')),
            ])
          else if (f.firstShort != null)
            Text('Pode faltar dinheiro a partir de ${day(f.firstShort!)}. Veja o que dá para adiar ou negociar.', style: context.t.bodySmall?.copyWith(color: q.dangerInk))
          else
            Text('Pelo previsto, o saldo cobre os próximos ${f.days} dias.', style: context.t.bodySmall?.copyWith(color: q.okInk)),
          if (f.everydayUnknown) Text('Sem limites nem histórico de gastos, o dia a dia ficou fora. Defina limites no Orçamento.', style: context.t.bodySmall),
        ]),
      ),
      if (f.items.isEmpty)
        Text('Nada previsto neste período.', style: context.t.bodyMedium)
      else
        QCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(children: [
            for (final it in f.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(width: 46, child: Text(it.date == null ? 'Mês' : day(it.date!), style: context.t.bodySmall)),
                  Expanded(
                    flex: 3,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(it.label, style: context.t.bodyMedium),
                      const SizedBox(height: 2),
                      CertaintyTag(it.c),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Flexible(flex: 2, child: _amount(context, '${it.amount > 0 ? '+' : '−'} ${v(it.amount.abs())}', context.t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: it.amount > 0 ? q.okInk : null))),
                ]),
              ),
          ]),
        ),
      Text('Compras no crédito entram quando você pagar a fatura. Receitas atrasadas não contam como garantidas.', style: context.t.bodySmall),
    ];
  }

  List<Widget> _months(BuildContext context, List<MonthForecast> m) {
    final st = AppScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String v(int c) => hide ? r'R$ ••••' : brl(c);
    final events = [for (var i = 0; i < m.length; i++) for (final e in m[i].events) (m[i].month, e)];
    final hasDebts = st.openDebts.isNotEmpty;
    final reserve = st.reserveGoal;
    return [
      if (events.isNotEmpty || hasDebts)
        QCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Marcos', style: context.t.titleSmall),
            const SizedBox(height: 6),
            if (events.isEmpty) Text('Nenhuma quitação ou meta alcançada neste período, no ritmo atual.', style: context.t.bodySmall),
            for (final (month, e) in events) KeyValueRow(e, monthLabel(monthStart(month))),
            if (hasDebts) KeyValueRow('Dívidas no fim do período', v(m.last.debtLeft), strong: true),
            if (reserve != null && reserve.target > 0) KeyValueRow('Reserva no fim do período (planejada)', v(m.last.reserve)),
          ]),
        ),
      for (final x in m)
        QCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(monthTitle(x.month), style: context.t.titleSmall),
            const SizedBox(height: 4),
            _row(context, 'Renda', x.income, Certainty.planned, v, plus: true),
            if (x.fixed > 0) _row(context, 'Contas fixas', x.fixed, Certainty.planned, v),
            if (x.installments > 0) _row(context, 'Parcelas do cartão', x.installments, Certainty.confirmed, v),
            if (x.debtPaid > 0) _row(context, 'Dívidas (pelo plano)', x.debtPaid, Certainty.planned, v),
            if (x.goals > 0) _row(context, 'Reserva e metas', x.goals, Certainty.planned, v),
            if (x.everyday > 0) _row(context, 'Dia a dia', x.everyday, Certainty.estimated, v),
            const Divider(height: 12),
            KeyValueRow('Sobra estimada', v(x.balance), strong: true, color: x.balance < 0 ? q.dangerInk : null),
            if (x.events.isNotEmpty) Text(x.events.join(' · '), style: context.t.bodySmall?.copyWith(color: q.okInk)),
          ]),
        ),
      Text('Renda e contas futuras são previstas pelo que está cadastrado. Mudou a renda? Edite o orçamento e a previsão muda junto.', style: context.t.bodySmall),
    ];
  }

  Widget _row(BuildContext context, String label, int amount, Certainty c, String Function(int) v, {bool plus = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(flex: 3, child: Text(label, style: context.t.bodyMedium)),
          CertaintyTag(c),
          const SizedBox(width: 8),
          Flexible(flex: 2, child: _amount(context, '${plus ? '+' : '−'} ${v(amount)}', context.t.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
        ]),
      );
}

// ───────── saúde financeira ─────────

Color healthColor(BuildContext context, Health h) => switch (h) {
      Health.good => context.q.okInk,
      Health.attention => context.q.warnInk,
      Health.problem => context.q.dangerInk,
      Health.unknown => context.q.muted,
    };

String healthWord(Health h) => switch (h) {
      Health.good => 'Bem',
      Health.attention => 'Atenção',
      Health.problem => 'Precisa agir',
      Health.unknown => 'Sem dados',
    };

/// Painel educativo da saúde financeira e da etapa em que a pessoa está.
class HealthPage extends StatelessWidget {
  const HealthPage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final h = healthOf(st.planInputs);
    return QPage(waves: false, header: const SubHeader('Saúde financeira', subtitle: 'Uma avaliação para acompanhar sua evolução.'), children: [
      QuitaHeroCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(h.headline, style: context.t.titleLarge?.copyWith(color: QColors.text)),
          const SizedBox(height: 6),
          Text(h.summary, style: const TextStyle(color: QColors.textMuted)),
          if (h.attention.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Ainda precisa de atenção: ${h.attention.map((i) => i.title.toLowerCase()).join(', ')}.', style: const TextStyle(color: QColors.text)),
          ],
        ]),
      ),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text('Sua etapa agora', style: context.t.titleSmall)), StatusChip(stageLabel(h.stage), tone: ChipTone.accent)]),
          const SizedBox(height: 6),
          Text(h.stageText, style: context.t.bodyMedium),
          const SizedBox(height: 4),
          Text('Recuperação, estabilidade e conquista convivem: dá para ter dívidas e começar uma reserva ao mesmo tempo.', style: context.t.bodySmall),
        ]),
      ),
      for (final i in h.items)
        QCard(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 5), decoration: BoxDecoration(color: healthColor(context, i.h), shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(i.title, style: context.t.titleSmall)),
                  Text(healthWord(i.h), style: context.t.labelMedium?.copyWith(color: healthColor(context, i.h))),
                ]),
                Text(i.text, style: context.t.bodySmall),
              ]),
            ),
          ]),
        ),
      Text('É uma avaliação educativa, feita no aparelho com os dados que você registrou. Não é pontuação de crédito nem promessa de aprovação de empréstimo.', style: context.t.bodySmall),
    ]);
  }
}

/// Cartão curto da saúde financeira para a tela Hoje.
class HealthCard extends StatelessWidget {
  const HealthCard({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final h = healthOf(st.planInputs);
    return QCard(
      onTap: onTap,
      child: Row(children: [
        const IconTile('energia', size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Saúde financeira', style: context.t.bodySmall),
            Text(h.headline, style: context.t.titleSmall),
            Text('Etapa: ${stageLabel(h.stage).toLowerCase()}', style: context.t.bodySmall),
          ]),
        ),
        QIcon('avancar', size: 18, color: context.q.muted),
      ]),
    );
  }
}
