import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/goals.dart';
import '../../domain/ledger.dart' show addMonths, monthKey;
import '../../domain/model.dart';
import '../../domain/savings.dart';
import '../../shared/chart.dart';
import '../../shared/widgets.dart';

Color goalColor(SavingsGoal g) => switch (g.icon) {
      'viagem' => const Color(0xFFFF5C8A),
      'carro' => QColors.warning,
      'curso' => QColors.info,
      'moradia' => QColors.purple,
      'conquista' => QColors.gold,
      'saude' => const Color(0xFFFF5C8A),
      'negocio' => QColors.warning,
      'equipamento' => QColors.info,
      _ => QColors.primary,
    };

String _months(int n) => '$n ${n == 1 ? 'mês' : 'meses'}';

/// Guardar: reserva de emergência e metas, com o dinheiro sempre no banco da pessoa.
/// "Guardado" é só o que foi registrado; contribuição planejada aparece à parte, como plano.
class SavePage extends StatelessWidget {
  const SavePage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    final reserve = st.reserveGoal;
    final boxes = st.goalsByPriority;
    final hint = st.reserveHint;

    return QPage(header: const SubHeader('Guardar', subtitle: 'Construa sua reserva e realize seus sonhos.'), children: [
      if (st.demo) const StatusChip('Dados de exemplo', tone: ChipTone.warn, icon: 'alerta'),
      if (reserve != null)
        _ReserveHero(goal: reserve, hide: hide, onTap: () => shell.push(GoalDetailPage(goalId: reserve.id)))
      else
        QuitaHeroCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconTile('escudo', color: QColors.gold),
              const SizedBox(width: 12),
              Expanded(child: Text('Comece sua reserva de emergência', style: context.t.titleMedium?.copyWith(color: QColors.text))),
            ]),
            const SizedBox(height: 10),
            Text(
              hint == null
                  ? 'Informe as despesas essenciais no orçamento ou registre seus gastos para o Quita sugerir um valor. O costume é guardar de 3 a 6 meses das despesas essenciais.'
                  : '${hint.reason} Sugestão: ${hide ? '••••' : brl(hint.target)} (${_months(hint.months)} de ${hide ? '••••' : brl(hint.essentials)}). Você escolhe o valor.',
              style: const TextStyle(color: QColors.textMuted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: QColors.accent, foregroundColor: QColors.background),
                onPressed: () => showGoalSheet(context, kind: GoalKind.reserve, target: hint?.target ?? 0),
                child: const Text('Criar reserva'),
              ),
            ),
          ]),
        ),
      SectionTitle('Metas e sonhos', trailing: TextButton(onPressed: () => showGoalSheet(context), child: const Text('Nova meta'))),
      if (boxes.isEmpty)
        EmptyState(icon: 'guardar', title: 'Nenhuma meta ainda', text: 'Viagem, curso, carro, casa, um negócio: defina o valor e o prazo, e o Quita calcula quanto guardar por mês.', action: 'Criar meta', onAction: () => showGoalSheet(context))
      else
        GridView(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 196),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final g in boxes) _GoalTile(goal: g, hide: hide, onTap: () => shell.push(GoalDetailPage(goalId: g.id)))],
        ),
      if (st.goals.isNotEmpty) const _MonthPlanCard(),
      const _SavingsSimulator(),
      Text('O Quita não guarda nem movimenta dinheiro. Ele anota o que você guardou no seu banco para acompanhar as metas.', style: context.t.bodySmall?.copyWith(color: q.muted)),
    ]);
  }
}

class _ReserveHero extends StatelessWidget {
  const _ReserveHero({required this.goal, required this.hide, required this.onTap});
  final SavingsGoal goal;
  final bool hide;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = st.goalProgress(goal);
    final expenses = st.budget.expenses;
    final ratio = p.ratio ?? 0.0;
    final monthsCover = expenses > 0 && goal.target > 0 ? (goal.target / expenses) : null;
    String v(int c) => hide ? '••••' : brl(c);
    return QuitaHeroCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Row(children: [
            const IconTile('escudo', color: QColors.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(goal.name, style: context.t.titleMedium?.copyWith(color: QColors.text)),
                Text(
                  goal.target == 0 ? 'Sem valor desejado' : monthsCover != null ? 'Desejado: ${pct(monthsCover, digits: 1).replaceAll('%', '')} ${monthsCover.round() == 1 ? 'mês' : 'meses'} de despesas essenciais' : 'Valor definido por você',
                  style: const TextStyle(color: QColors.textMuted, fontSize: 13),
                ),
              ]),
            ),
            const QIcon('avancar', size: 20, color: QColors.textMuted),
          ]),
        ),
        const SizedBox(height: 14),
        const Text('Guardado (registrado por você)', style: TextStyle(color: QColors.textMuted, fontSize: 13)),
        MoneyText(p.saved, hidden: hide, style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: QSize.displayMoney, fontWeight: FontWeight.w800, color: QColors.text)),
        const SizedBox(height: 12),
        QProgressBar(value: ratio, label: 'Reserva guardada', height: 14, track: Colors.white.withValues(alpha: .12)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Text(goal.target > 0 ? (p.rest > 0 ? 'Desejado ${v(goal.target)} · faltam ${v(p.rest)}' : 'Desejado ${v(goal.target)} · alcançado') : 'Sem valor desejado',
                style: const TextStyle(color: QColors.text)),
          ),
          Text(goal.target > 0 ? '${(ratio * 100).round()}%' : '—', style: const TextStyle(fontWeight: FontWeight.w800, color: QColors.text, fontSize: 16)),
        ]),
        const SizedBox(height: 6),
        Text(
          [
            if (goal.monthly > 0) 'Planejado: ${v(goal.monthly)} por mês (ainda não é guardado)',
            if (goal.bank != null) 'Fica em: ${goal.bank}',
          ].join(' · ').ifEmpty('Sem contribuição planejada. Toque na reserva para planejar.'),
          style: const TextStyle(color: QColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: QColors.accent, foregroundColor: QColors.background),
            onPressed: () => showSavingsMoveSheet(context, goal),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [QIcon('adicionar', size: 20, color: QColors.background), SizedBox(width: 8), Flexible(child: Text('Registrar valor guardado', overflow: TextOverflow.ellipsis))]),
          ),
        ),
      ]),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal, required this.hide, required this.onTap});
  final SavingsGoal goal;
  final bool hide;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final c = goalColor(goal);
    final p = st.goalProgress(goal);
    final ratio = p.ratio;
    final off = p.status == GoalStatus.behind || p.status == GoalStatus.late;
    final line = goal.deadline != null ? 'Prazo ${deadlineLabel(goal.deadline!)}' : 'Sem prazo';
    return Semantics(
      button: true,
      label: '${goal.name}, prioridade ${priorityLabels[goal.priority].toLowerCase()}: ${hide ? 'valor oculto' : brl(p.saved)} guardados'
          '${ratio != null ? ', ${(ratio * 100).round()}% da meta' : ''}, $line${off ? ', fora do ritmo do prazo' : ''}',
      excludeSemantics: true,
      child: QCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconTile(goal.icon, color: c, size: 40),
            const Spacer(),
            if (goal.priority == 0) const StatusChip('Alta', tone: ChipTone.accent),
          ]),
          const Spacer(),
          Text(goal.name, style: context.t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          MoneyText(p.saved, hidden: hide, style: context.t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (ratio != null) ...[
            QProgressBar(value: ratio, color: c, height: 7),
            const SizedBox(height: 4),
            Text('${(ratio * 100).round()}% da meta', style: context.t.bodySmall),
          ] else
            Text('Sem meta', style: context.t.bodySmall),
          Text(line, style: context.t.bodySmall?.copyWith(color: off ? context.q.warnInk : null), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}

/// O mês das metas: contribuições planejadas, o que o orçamento reserva e o que sobra. Planejado não é guardado.
class _MonthPlanCard extends StatelessWidget {
  const _MonthPlanCard();
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String v(int c) => hide ? r'R$ ••••' : brl(c);
    final planned = st.plannedMonthly();
    final b = st.budget;
    final room = b.income - b.expenses - b.plan;
    final savedNow = st.savedThisMonth;
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconTile('plano', size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text('Plano do mês para as metas', style: context.t.titleSmall)),
        ]),
        const SizedBox(height: 12),
        KeyValueRow('Contribuições planejadas', '${v(planned)}/mês'),
        KeyValueRow('Registrado como guardado neste mês', v(savedNow)),
        if (b.income > 0) KeyValueRow('Sobra depois de essenciais e dívidas', '${v(room)}/mês', color: room < planned ? q.warnInk : null),
        const SizedBox(height: 6),
        if (b.income > 0 && planned > room)
          Text('As metas pedem mais do que sobra no mês. Guardar esse valor tiraria dinheiro das despesas essenciais ou do plano de dívidas. Revise as contribuições nas metas.',
              style: context.t.bodySmall?.copyWith(color: q.warnInk))
        else if (planned != b.reserve) ...[
          Text('No orçamento, a reserva do mês está em ${v(b.reserve)}. "Quanto posso gastar" separa esse valor; as metas planejam ${v(planned)}.', style: context.t.bodySmall),
          const SizedBox(height: 8),
          SecondaryButton('Usar ${v(planned)} no orçamento', icon: 'check', onPressed: () async {
            await st.useGoalsInBudget();
            if (context.mounted) toast(context, 'Reserva do mês no orçamento: ${brl(planned)}.');
          }),
        ] else
          Text('O orçamento reserva o mesmo valor que as metas planejam. Ele só conta como guardado quando você registrar.', style: context.t.bodySmall),
      ]),
    );
  }
}

/// Simulador de rendimento: valor inicial, aporte, taxa e prazo. Separa o que foi guardado do rendimento.
class _SavingsSimulator extends StatefulWidget {
  const _SavingsSimulator();
  @override
  State<_SavingsSimulator> createState() => _SavingsSimulatorState();
}

class _SavingsSimulatorState extends State<_SavingsSimulator> {
  late final TextEditingController start, monthly, rate, months;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final st = AppScope.read(context);
    final p = st.savingsPlan;
    start = TextEditingController(text: centsToInput(st.savedTotal));
    monthly = TextEditingController(text: centsToInput(p.monthly));
    rate = TextEditingController(text: p.rate.toString().replaceAll('.', ','));
    months = TextEditingController(text: '${p.months}');
  }

  @override
  void dispose() {
    for (final c in [start, monthly, rate, months]) {
      c.dispose();
    }
    super.dispose();
  }

  double? get _rate {
    final r = double.tryParse(rate.text.trim().replaceAll(',', '.'));
    return r == null || r < 0 || r > 20 ? null : r;
  }

  int? get _months {
    final m = int.tryParse(months.text.trim());
    return m == null || m < 1 || m > 600 ? null : m;
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    final s0 = parseCents(start.text), m0 = parseCents(monthly.text), r0 = _rate, n0 = _months;
    final valid = s0 != null && m0 != null && r0 != null && n0 != null;
    final pts = valid ? project(s0, m0, r0, n0) : const <int>[];
    final base = valid ? [for (var i = 0; i <= n0; i++) s0 + m0 * i] : const <int>[];
    final topRate = st.openDebts.map((d) => d.rate).whereType<double>().fold<double?>(null, (a, r) => a == null || r > a ? r : a);
    String v(int c) => hide ? r'R$ ••••' : brl(c);

    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconTile('simular', size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text('Quanto o dinheiro guardado pode render', style: context.t.titleSmall)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _field(start, 'Valor inicial', money: true)),
          const SizedBox(width: 10),
          Expanded(child: _field(monthly, 'Aporte mensal', money: true)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _field(rate, 'Taxa % ao mês', error: rate.text.isNotEmpty && r0 == null ? 'De 0 a 20' : null)),
          const SizedBox(width: 10),
          Expanded(child: _field(months, 'Prazo (meses)', error: months.text.isNotEmpty && n0 == null ? 'De 1 a 600' : null)),
        ]),
        const SizedBox(height: 14),
        if (!valid)
          Text('Preencha os quatro campos com valores válidos para ver a simulação.', style: context.t.bodyMedium)
        else ...[
          KeyValueRow('Total em $n0 ${n0 == 1 ? 'mês' : 'meses'}', v(pts.last), strong: true),
          KeyValueRow('O que você guardou', v(base.last)),
          KeyValueRow('Rendimento estimado', v(pts.last - base.last), color: q.okInk),
          const SizedBox(height: 10),
          FinancialChart(
            title: 'Valor guardado',
            now: st.now,
            hidden: hide,
            height: 170,
            series: [ChartSeries('Com rendimento', pts, QColors.accent), ChartSeries('Só o que você guardou', base, QColors.info, dashed: true)],
          ),
        ],
        if (topRate != null && r0 != null && topRate > r0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Sua dívida mais cara cobra ${pct(topRate)} ao mês, mais do que esta taxa rende. Fora a reserva de emergência, quitar a dívida costuma valer mais.', style: context.t.bodySmall?.copyWith(color: q.warnInk)),
          ),
        const SizedBox(height: 6),
        Text('Estimativa antes de impostos e taxas. Não é recomendação de investimento.', style: context.t.bodySmall),
        const SizedBox(height: 10),
        SecondaryButton('Salvar aporte e taxa', icon: 'check', onPressed: valid
            ? () async {
                await st.setSavingsPlan(SavingsPlan(monthly: m0, rate: r0, months: n0));
                if (context.mounted) toast(context, 'Simulação salva neste aparelho.');
              }
            : null),
      ]),
    );
  }

  Widget _field(TextEditingController c, String label, {bool money = false, String? error}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, prefixText: money ? r'R$ ' : null, errorText: error ?? (money && c.text.isNotEmpty && parseCents(c.text) == null ? 'Valor inválido' : null), isDense: true),
      );
}

/// Detalhe da meta: guardado (registrado), valor desejado, prazo, plano, onde fica o dinheiro e histórico com desfazer.
class GoalDetailPage extends StatelessWidget {
  const GoalDetailPage({super.key, required this.goalId});
  final int goalId;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final g = st.goalById(goalId);
    if (g == null) return QPage(header: const SubHeader('Meta'), children: [Text('Esta meta foi excluída.', style: context.t.bodyLarge)]);
    final hide = st.privacy;
    final p = st.goalProgress(g);
    final moves = st.movesFor(g.id);
    final c = goalColor(g);
    String v(int x) => hide ? '••••' : brl(x);
    final off = p.status == GoalStatus.behind || p.status == GoalStatus.late;
    return QPage(header: SubHeader(g.name, subtitle: '${goalKindLabel(g.kind)} · prioridade ${priorityLabels[g.priority].toLowerCase()}'), children: [
      QuitaHeroCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconTile(g.icon, color: g.kind == GoalKind.reserve ? QColors.gold : c),
            const SizedBox(width: 12),
            const Expanded(child: Text('Guardado até agora (registrado por você)', style: TextStyle(color: QColors.textMuted))),
          ]),
          const SizedBox(height: 8),
          MoneyText(p.saved, hidden: hide, style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: QSize.displayMoney, fontWeight: FontWeight.w800, color: QColors.text)),
          const SizedBox(height: 10),
          if (p.ratio != null) ...[
            QProgressBar(value: p.ratio!, label: 'Meta', height: 12, track: Colors.white.withValues(alpha: .12)),
            const SizedBox(height: 6),
            Text('${(p.ratio! * 100).round()}% de ${v(g.target)}${p.rest > 0 ? ' · faltam ${v(p.rest)}' : ' · meta alcançada'}', style: const TextStyle(color: QColors.text)),
          ] else
            const Text('Sem valor desejado.', style: TextStyle(color: QColors.textMuted)),
        ]),
      ),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          KeyValueRow('Prazo', g.deadline == null ? 'Sem prazo' : deadlineLabel(g.deadline!)),
          KeyValueRow('Contribuição planejada', g.monthly > 0 ? '${v(g.monthly)}/mês' : 'Nenhuma'),
          if (p.needed != null && p.needed! > 0) KeyValueRow('Necessário para o prazo', '${v(p.needed!)}/mês'),
          KeyValueRow('Onde o dinheiro fica', g.bank ?? 'Não informado'),
          const SizedBox(height: 8),
          Text(goalStatusText(g, p, st.now, hide: hide), style: context.t.bodyMedium?.copyWith(color: off ? context.q.warnInk : null)),
          const SizedBox(height: 6),
          Text('A contribuição planejada é um plano: só conta como guardado quando você registrar. Atualizar o valor direto do banco ainda não está disponível; ele depende do Open Finance.', style: context.t.bodySmall),
          if (g.target > 0 && p.rest > 0) ...[
            const SizedBox(height: 12),
            PrimaryButton(st.openDebts.isEmpty ? 'Planejar contribuição' : 'Planejar: guardar ou quitar', icon: 'plano', onPressed: () => showGoalPlanSheet(context, g)),
          ],
        ]),
      ),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ActionRow(icon: 'adicionar', title: 'Registrar valor guardado', subtitle: 'Anote um depósito feito no seu banco.', onTap: () => showSavingsMoveSheet(context, g)),
          ActionRow(icon: 'carteira', title: 'Registrar retirada', subtitle: 'Anote quando usar parte do valor.', onTap: p.saved > 0 ? () => showSavingsMoveSheet(context, g, withdraw: true) : null),
          ActionRow(icon: 'editar', title: 'Editar meta', subtitle: 'Valor, prazo, prioridade e banco.', onTap: () => showGoalSheet(context, goal: g)),
          ActionRow(
            icon: 'alerta',
            title: 'Excluir meta',
            iconColor: context.q.dangerInk,
            onTap: () async {
              final ok = await confirmSheet(context, title: 'Excluir "${g.name}"?', text: 'A meta e os registros dela saem do app. Isto não mexe no dinheiro de verdade, que continua onde você guardou.', confirm: 'Excluir meta', danger: true);
              if (!ok || !context.mounted) return;
              final nav = Navigator.of(context);
              await st.deleteGoal(g);
              nav.maybePop();
            },
          ),
        ]),
      ),
      const SectionTitle('Histórico'),
      if (moves.isEmpty)
        Text('Nenhum valor registrado ainda.', style: context.t.bodyMedium)
      else
        QCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final m in moves)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.isReversal ? 'Desfeito' : m.amount > 0 ? 'Guardado' : 'Retirado', style: context.t.titleSmall?.copyWith(decoration: m.reversed ? TextDecoration.lineThrough : null)),
                      Text('${brDate(m.date)}${m.note != null ? ' · ${m.note}' : ''}${m.reversed ? ' · desfeito' : ''}', style: context.t.bodySmall),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Flexible(flex: 2, child: MoneyText(m.amount.abs(), hidden: hide, prefix: m.amount > 0 ? '+ ' : '− ', style: context.t.titleSmall, textAlign: TextAlign.end)),
                  if (!m.reversed && !m.isReversal)
                    TextButton(
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48)),
                      onPressed: () async {
                        final err = await st.undoSavings(m);
                        if (context.mounted) toast(context, err ?? 'Registro desfeito.');
                      },
                      child: const Text('Desfazer'),
                    )
                  else
                    const SizedBox(width: 8),
                ]),
              ),
          ]),
        ),
    ]);
  }
}

/// Criar ou editar meta: nome, tipo, valor desejado, prazo, contribuição, prioridade, banco e ícone.
Future<void> showGoalSheet(BuildContext context, {SavingsGoal? goal, GoalKind kind = GoalKind.goal, int target = 0}) async {
  final st = AppScope.read(context);
  final ok = await showModalBottomSheet<_GoalForm>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _GoalSheet(goal: goal, kind: kind, target: target),
  );
  if (ok == null || !context.mounted) return;
  if (goal == null) {
    final g = await st.addGoal(name: ok.name, kind: ok.kind, target: ok.target, icon: ok.icon, deadline: ok.deadline, priority: ok.priority, monthly: ok.monthly, bank: ok.bank);
    if (context.mounted) toast(context, 'Meta "${g.name}" criada.');
  } else {
    await st.editGoal(goal, name: ok.name, kind: ok.kind, target: ok.target, icon: ok.icon, deadline: ok.deadline, priority: ok.priority, monthly: ok.monthly, bank: ok.bank);
    if (context.mounted) toast(context, 'Meta atualizada.');
  }
}

class _GoalForm {
  final String name, icon;
  final GoalKind kind;
  final int target, priority, monthly;
  final String? deadline, bank;
  const _GoalForm(this.name, this.kind, this.target, this.icon, this.deadline, this.priority, this.monthly, this.bank);
}

class _GoalSheet extends StatefulWidget {
  const _GoalSheet({required this.goal, required this.kind, required this.target});
  final SavingsGoal? goal;
  final GoalKind kind;
  final int target;
  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, tgt, monthly, bank;
  late GoalKind k;
  late String icon;
  String? deadline;
  late int priority;

  @override
  void initState() {
    super.initState();
    final g = widget.goal;
    k = g?.kind ?? widget.kind;
    name = TextEditingController(text: g?.name ?? (k == GoalKind.reserve ? 'Reserva de emergência' : ''));
    final t0 = g?.target ?? widget.target;
    tgt = TextEditingController(text: t0 > 0 ? centsToInput(t0) : '')..addListener(_changed);
    monthly = TextEditingController(text: (g?.monthly ?? 0) > 0 ? centsToInput(g!.monthly) : '')..addListener(_changed);
    bank = TextEditingController(text: g?.bank ?? '');
    icon = g?.icon ?? (k == GoalKind.reserve ? 'escudo' : 'guardar');
    deadline = g?.deadline;
    priority = g?.priority ?? (k == GoalKind.reserve ? 0 : 1);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    for (final c in [name, tgt, monthly, bank]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final g = widget.goal;
    final hasReserve = st.reserveGoal != null && st.reserveGoal != g;
    final saved = g == null ? 0 : st.saved(g.id);
    final t = parseCents(tgt.text) ?? 0;
    final needed = neededMonthly(saved, t, deadline, st.now);
    final hint = k == GoalKind.reserve ? st.reserveHint : null;
    final cur = monthKey(st.now);
    final options = [for (var i = 1; i <= 120; i++) addMonths(cur, i)];
    if (deadline != null && !options.contains(deadline)) options.insert(0, deadline!);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: form,
        child: ListView(shrinkWrap: true, children: [
          Text(g == null ? (k == GoalKind.reserve ? 'Nova reserva' : 'Nova meta') : 'Editar meta', style: context.t.titleLarge),
          const SizedBox(height: 14),
          TextFormField(controller: name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome'), validator: (v) => (v ?? '').trim().isEmpty ? 'Dê um nome para a meta.' : null),
          const SizedBox(height: 8),
          Text('Tipo', style: context.t.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final x in GoalKind.values)
              if (x != GoalKind.reserve || !hasReserve) ChoiceChip(label: Text(goalKindLabel(x)), selected: k == x, onSelected: (_) => setState(() => k = x)),
          ]),
          const SizedBox(height: 14),
          if (hint != null) ...[
            Text(hint.reason, style: context.t.bodyMedium),
            const SizedBox(height: 4),
            Text(hint.fromBudget ? 'Despesas essenciais do orçamento: ${brl(hint.essentials)} por mês.' : 'Sem essenciais no orçamento: usei a média gasta nos últimos meses, ${brl(hint.essentials)}.', style: context.t.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in reserveMonthOptions)
                ChoiceChip(
                  label: Text('${_months(m)}: ${brl(hint.amountFor(m))}${m == hint.months ? ' · sugerido' : ''}'),
                  selected: t == hint.amountFor(m),
                  onSelected: (_) => tgt.text = centsToInput(hint.amountFor(m)),
                ),
            ]),
            const SizedBox(height: 12),
          ],
          FormMoneyField(controller: tgt, label: 'Valor desejado', required: false, helper: 'Deixe vazio para guardar sem meta.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: deadline,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Prazo'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Sem prazo')),
              for (final m in options) DropdownMenuItem<String?>(value: m, child: Text('${deadlineLabel(m)} (em ${_months(math.max(0, monthsUntil(m, st.now)))})')),
            ],
            onChanged: (v) => setState(() => deadline = v),
          ),
          const SizedBox(height: 12),
          FormMoneyField(controller: monthly, label: 'Contribuição mensal planejada', required: false, helper: 'É um plano. Só conta como guardado quando você registrar.'),
          if (needed != null && needed > 0) ...[
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text('Para chegar em ${deadlineLabel(deadline!)}: ${brl(needed)} por mês.', style: context.t.bodyMedium)),
              TextButton(onPressed: () => monthly.text = centsToInput(needed), child: const Text('Usar')),
            ]),
          ],
          const SizedBox(height: 12),
          Text('Prioridade', style: context.t.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [for (var i = 0; i < 3; i++) ChoiceChip(label: Text(priorityLabels[i]), selected: priority == i, onSelected: (_) => setState(() => priority = i))]),
          const SizedBox(height: 12),
          TextField(controller: bank, maxLength: 40, decoration: const InputDecoration(labelText: 'Onde o dinheiro fica (opcional)', helperText: 'Banco ou conta onde você guarda. O valor continua manual.')),
          const SizedBox(height: 8),
          Text('Ícone', style: context.t.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in goalIcons)
              Semantics(
                button: true,
                selected: icon == i,
                label: 'Ícone $i',
                child: InkWell(
                  borderRadius: BorderRadius.circular(QSize.radiusIcon),
                  onTap: () => setState(() => icon = i),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(QSize.radiusIcon + 2), border: Border.all(color: icon == i ? context.q.accentInk : Colors.transparent, width: 2)),
                    child: IconTile(i, size: 44),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 18),
          PrimaryButton(g == null ? 'Criar meta' : 'Salvar', icon: 'check', onPressed: () {
            if (!form.currentState!.validate()) return;
            Navigator.pop(context, _GoalForm(name.text, k, parseCents(tgt.text) ?? 0, icon, deadline, priority, parseCents(monthly.text) ?? 0, bank.text));
          }),
        ]),
      ),
    );
  }
}

/// Planejar a contribuição. Com dívidas, compara quatro formas de usar o mesmo valor e mostra o efeito de cada uma.
/// Nada muda até a pessoa aplicar a escolha.
Future<void> showGoalPlanSheet(BuildContext context, SavingsGoal g) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _GoalPlanSheet(goal: g),
    );

class _GoalPlanSheet extends StatefulWidget {
  const _GoalPlanSheet({required this.goal});
  final SavingsGoal goal;
  @override
  State<_GoalPlanSheet> createState() => _GoalPlanSheetState();
}

class _GoalPlanSheetState extends State<_GoalPlanSheet> {
  late final TextEditingController amount;
  ChoiceKind? picked;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    final p = st.goalProgress(widget.goal);
    final start = widget.goal.monthly > 0 ? widget.goal.monthly : (p.needed ?? 0);
    amount = TextEditingController(text: start > 0 ? centsToInput(start) : '')..addListener(() => setState(() => picked = null));
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final g = widget.goal;
    final p = st.goalProgress(g);
    final x = parseCents(amount.text) ?? 0;
    final d = x > 0 ? st.decisionFor(g, x) : null;
    final choice = d?.of(picked ?? d.suggested);
    final room = st.budget.income - st.budget.expenses - st.budget.plan - st.plannedMonthly(except: g);
    final base = st.sim;
    String goalWhen(int? m) => m == null ? 'não chega em 50 anos' : m == 0 ? 'já alcançada' : 'chega em ${endLabel(m, st.now)}';

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: ListView(shrinkWrap: true, children: [
        Text('Planejar "${g.name}"', style: context.t.titleLarge),
        const SizedBox(height: 4),
        Text('Faltam ${brl(p.rest)}.${p.needed != null && p.needed! > 0 ? ' Para chegar em ${deadlineLabel(g.deadline!)}, seriam ${brl(p.needed!)} por mês.' : ''}', style: context.t.bodyMedium),
        const SizedBox(height: 14),
        TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Valor por mês para decidir', prefixText: r'R$ ', errorText: amount.text.isNotEmpty && parseCents(amount.text) == null ? 'Valor inválido' : null),
        ),
        const SizedBox(height: 8),
        if (st.budget.income > 0 && x > room)
          Text(
            room <= 0
                ? 'Hoje não sobra nada depois das despesas essenciais, do plano de dívidas e das outras metas. Guardar este valor tiraria dinheiro de uma obrigação.'
                : 'Sobram ${brl(room)} por mês depois das despesas essenciais, do plano de dívidas e das outras metas. ${brl(x)} não cabe sem mexer em outra coisa.',
            style: context.t.bodySmall?.copyWith(color: q.warnInk),
          ),
        if (x > 0 && d == null) ...[
          const SizedBox(height: 8),
          Text('Com ${brl(x)} por mês, "${g.name}" ${goalWhen(monthsToTarget(p.saved, g.target, x))}. A conta usa só as contribuições, sem rendimento.', style: context.t.bodyMedium),
          const SizedBox(height: 14),
          PrimaryButton('Salvar contribuição', icon: 'check', onPressed: () async {
            final nav = Navigator.of(context);
            await st.editGoal(g, name: g.name, kind: g.kind, target: g.target, icon: g.icon, deadline: g.deadline, monthly: x, bank: g.bank);
            nav.pop();
            if (context.mounted) toast(context, 'Contribuição planejada: ${brl(x)} por mês.');
          }),
        ],
        if (d != null) ...[
          const SizedBox(height: 8),
          Text('Você tem dívidas abertas. O mesmo valor pode ir para a meta, para as dívidas ou ser dividido. Hoje as dívidas terminam em ${base.ok ? endLabel(base.months, st.now) : 'prazo indefinido'}, com ${brl(base.interest)} de juros estimados.',
              style: context.t.bodyMedium),
          if (!d.minimumsCovered) ...[
            const SizedBox(height: 6),
            Text('Atenção: o plano de dívidas não cobre as parcelas mínimas.', style: context.t.bodySmall?.copyWith(color: q.dangerInk)),
          ],
          const SizedBox(height: 12),
          for (final c in d.choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: QCard(
                onTap: () => setState(() => picked = c.kind),
                borderColor: c == choice ? q.accentInk : null,
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(c == choice ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20, color: c == choice ? q.accentInk : q.muted),
                    const SizedBox(width: 8),
                    Expanded(child: Text(choiceTitle(c.kind), style: context.t.titleSmall)),
                    if (c.kind == d.suggested) const StatusChip('Sugerido', tone: ChipTone.accent),
                  ]),
                  const SizedBox(height: 6),
                  Text('Meta: ${brl(c.toGoal)}/mês · ${goalWhen(c.goalMonths)}', style: context.t.bodyMedium),
                  Text(
                    'Dívidas: ${c.toDebts > 0 ? '+${brl(c.toDebts)}/mês · ' : ''}${c.debtsOk ? 'quitadas em ${endLabel(c.debtMonths, st.now)}' : 'prazo indefinido'}'
                    '${c.interest < base.interest ? ' · ${brl(base.interest - c.interest)} a menos de juros' : ''}',
                    style: context.t.bodyMedium,
                  ),
                ]),
              ),
            ),
          Text(d.why, style: context.t.bodySmall),
          const SizedBox(height: 4),
          Text('Depois de quitar as dívidas, a conta passa o valor todo para a meta. Rendimento não entra, para não prometer ganho.', style: context.t.bodySmall),
          const SizedBox(height: 14),
          PrimaryButton('Aplicar esta escolha', icon: 'check', onPressed: () async {
            final c = choice!;
            if (c.toDebts > 0) {
              final ok = await confirmSheet(context,
                  title: 'Aplicar "${choiceTitle(c.kind)}"?',
                  text: 'A contribuição de "${g.name}" fica em ${brl(c.toGoal)} por mês, e o plano de dívidas passa de ${brl(st.budget.plan)} para ${brl(st.budget.plan + c.toDebts)} por mês. Pagamentos já registrados não mudam.',
                  confirm: 'Aplicar');
              if (!ok || !context.mounted) return;
            }
            final nav = Navigator.of(context);
            await st.applyGoalChoice(g, c);
            nav.pop();
            if (context.mounted) toast(context, c.toDebts > 0 ? 'Plano atualizado: ${brl(c.toGoal)} na meta e +${brl(c.toDebts)} nas dívidas.' : 'Contribuição planejada: ${brl(c.toGoal)} por mês.');
          }),
        ],
      ]),
    );
  }
}

/// Registrar valor guardado ou retirado. Não transfere dinheiro.
Future<void> showSavingsMoveSheet(BuildContext context, SavingsGoal g, {bool withdraw = false}) async {
  final st = AppScope.read(context);
  final saved = st.saved(g.id);
  final amount = TextEditingController();
  final note = TextEditingController();
  var date = st.now;
  final form = GlobalKey<FormState>();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: ListView(shrinkWrap: true, children: [
            Text(withdraw ? 'Registrar retirada' : 'Registrar valor guardado', style: ctx.t.titleLarge),
            const SizedBox(height: 4),
            Text('${g.name} · ${st.privacy ? 'valor oculto' : '${brl(saved)} registrados'}. Isto só anota o que você fez no seu banco.', style: ctx.t.bodyMedium),
            const SizedBox(height: 16),
            FormMoneyField(controller: amount, label: withdraw ? 'Valor retirado' : 'Valor guardado', allowZero: false, max: withdraw ? saved : 1000000000000),
            const SizedBox(height: 12),
            DateField(label: 'Data', value: date, first: DateTime(st.now.year - 2), last: st.now, onChanged: (d) => set(() => date = d)),
            const SizedBox(height: 12),
            TextField(controller: note, maxLength: 80, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
            const SizedBox(height: 8),
            PrimaryButton('Confirmar registro', icon: 'check', onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            }),
          ]),
        ),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final v = parseCents(amount.text)!;
  final before = st.saved(g.id);
  final err = await st.moveSavings(g, withdraw ? -v : v, isoDate(date), note: note.text.trim().isEmpty ? null : note.text.trim());
  if (!context.mounted) return;
  if (err != null) {
    toast(context, err);
    return;
  }
  HapticFeedback.lightImpact();
  final reached = !withdraw && g.target > 0 && before < g.target && before + v >= g.target;
  toast(context, reached ? 'Meta de "${g.name}" alcançada!' : withdraw ? '${brl(v)} retirados de "${g.name}".' : '${brl(v)} guardados em "${g.name}".');
}
