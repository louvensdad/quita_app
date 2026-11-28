import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart' show QPage, QuitaAppBar, PageTitle, ShellScope;
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../money/money_page.dart';
import '../plan/planning_pages.dart';
import 'categories_page.dart';
import 'entries_page.dart';
import 'entry_form_page.dart';
import 'recurring_page.dart';

/// Orçamento: o que foi registrado no mês (real) e o que foi planejado.
/// Planejado: disponível = renda − essenciais − reserva; margem = disponível − plano. Negativo é sinalizado.
class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  String? _month;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final month = _month ?? st.currentMonth;
    final b = st.budget;
    final q = context.q;
    final hide = st.privacy;
    final inc = b.income;
    double share(int v) => inc > 0 ? v / inc * 100 : 0;
    final rows = [('moradia', 'Essenciais', b.expenses, QColors.primary), ('guardar', 'Reserva', b.reserve, QColors.info), ('cartao', 'Dívidas (plano)', b.plan, QColors.gold)];
    final mins = st.minimums;
    final tip = b.income == 0
        ? 'Informe sua renda para calcular o disponível.'
        : b.expenses + b.reserve > b.income
            ? 'Essencial e reserva passam da renda. Revise os valores antes de assumir pagamentos.'
            : mins > b.available
                ? 'As parcelas (${brl(mins)}) passam do disponível (${brl(b.available)}). Proteja o essencial e considere negociar.'
                : b.margin < 0
                    ? 'O plano de ${brl(b.plan)} passa do disponível em ${brl(-b.margin)}. Reduza o plano para não tirar do essencial.'
                    : b.plan < mins
                        ? 'O plano paga menos que as parcelas (${brl(mins)}). Ajuste se o disponível permitir.'
                        : 'Você está no caminho certo! Sobram ${brl(b.margin)} depois do plano.';
    final shell = ShellScope.of(context);
    return QPage(
        header: const QuitaAppBar(),
        floating: FloatingActionButton.large(
          onPressed: () => shell.push(const EntryFormPage()),
          tooltip: 'Novo lançamento',
          backgroundColor: QColors.accent,
          foregroundColor: QColors.background,
          shape: const CircleBorder(),
          child: const QIcon('adicionar', size: 34, color: QColors.background),
        ),
        children: [
      PageTitle('Meu orçamento', subtitle: 'Controle seus gastos e mantenha o foco no seu plano.', icon: 'orcamento'),
      QuitaHeroCard(
        child: Row(children: [
          const IconTile('carteira', size: 48, color: QColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Renda mensal', style: TextStyle(color: Color(0xFFCFE0D6), fontWeight: FontWeight.w600)),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MoneyText(inc, hidden: hide, style: context.t.displaySmall?.copyWith(color: QColors.text, fontSize: 30))),
              if (b.incomeDay != null) Text('Recebe no dia ${b.incomeDay}', style: const TextStyle(color: Color(0xFFABC0B6), fontSize: 12)),
            ]),
          ),
        ]),
      ),
      ..._monthSections(context, month),
      SectionTitle('Planejado para o mês', trailing: StatusChip('valores fixos', icon: 'calendario')),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Como você está usando?', style: context.t.titleMedium),
          const SizedBox(height: 6),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                IconTile(r.$1, size: 42, color: r.$4),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text(r.$2, style: context.t.titleSmall?.copyWith(fontSize: 14))), MoneyText(r.$3, hidden: hide, style: context.t.labelLarge)]),
                    const SizedBox(height: 8),
                    QProgressBar(value: share(r.$3) / 100, color: r.$4, label: '${r.$2} em relação à renda'),
                  ]),
                ),
                const SizedBox(width: 10),
                Container(
                  constraints: const BoxConstraints(minWidth: 52),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(color: q.raised, borderRadius: BorderRadius.circular(12)),
                  child: Text('${share(r.$3).round()}%', textAlign: TextAlign.center, style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
        ]),
      ),
      QuitaHeroCard(
        borderColor: b.margin < 0 ? QColors.error.withValues(alpha: .6) : null,
        child: Row(children: [
          IconTile(b.margin < 0 ? 'alerta' : 'check', size: 44, color: b.margin < 0 ? QColors.error : QColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.margin < 0 ? 'O plano passa da renda em' : 'Margem do mês', style: const TextStyle(color: Color(0xFFCFE0D6), fontWeight: FontWeight.w600)),
              MoneyText(b.margin.abs(), hidden: hide, style: context.t.titleLarge?.copyWith(color: b.margin < 0 ? const Color(0xFFFF8E8A) : QColors.text, fontSize: 24)),
              Text('Disponível ${hide ? '••••' : brl(b.available)} menos o plano', style: const TextStyle(color: Color(0xFFABC0B6), fontSize: 12)),
            ]),
          ),
        ]),
      ),
      QCard(
        borderColor: QColors.gold.withValues(alpha: .5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          QIcon('energia', size: 28, color: q.warnInk),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Dica do Quita', style: context.t.titleSmall),
              const SizedBox(height: 4),
              Text(hide ? 'Desligue o modo discreto para ver a dica com valores.' : tip, style: context.t.bodyMedium?.copyWith(color: q.text)),
              const SizedBox(height: 4),
              Text('Dica local, calculada por regras a partir do seu orçamento. Não é IA.', style: context.t.bodySmall),
            ]),
          ),
        ]),
      ),
      SizedBox(
        height: 56,
        child: FilledButton(
          onPressed: () => showBudgetSheet(context),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [QIcon('editar', size: 20), SizedBox(width: 8), Text('Editar orçamento', style: TextStyle(fontSize: 16))]),
        ),
      ),
      Text('Evite contar duas vezes: as parcelas das dívidas já entram no plano. Não as inclua nas despesas essenciais.', style: context.t.bodySmall),
      const SizedBox(height: 72),
    ]);
  }

  /// Mês registrado: total real, limites, categorias, recorrentes e comparação.
  List<Widget> _monthSections(BuildContext context, String month) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String m(int c) => hide ? r'R$ ••••' : brl(c);
    final s = st.summary(month);
    final current = month == st.currentMonth;
    final paces = st.limitsIn(month)..sort((a, b) => b.used.compareTo(a.used));
    final warn = current ? paces.where((p) => p.state != LimitState.ok).toList() : <LimitPace>[];
    final limited = {for (final p in paces) p.categoryId: p};
    final cats = {...s.spentBy.keys, ...limited.keys}.map((id) => st.category(id)).whereType<Category>().toList()
      ..sort((a, b) => (s.spentBy[b.id] ?? 0).compareTo(s.spentBy[a.id] ?? 0));
    final pending = current ? pendingIn(st.ledger, month) : <Occurrence>[];
    final trend = st.trendsIn(month).where((t) => t.monthsUsed > 0 && t.average > 0 && t.delta.abs() >= 1000).toList();
    final up = trend.where((t) => t.delta > 0).take(3).toList();
    // Com o mês em andamento, gastar menos que a média é o esperado (contas ainda vão chegar): só fechado mostra as quedas.
    final down = current ? <CategoryTrend>[] : (trend.where((t) => t.delta < 0).toList()..sort((a, b) => a.delta.compareTo(b.delta)));
    final hasPrevious = st.trendsIn(month).any((t) => t.monthsUsed > 0);
    final empty = s.spent == 0 && s.income == 0 && s.transfers + s.cardPayments == 0;
    Color barColor(LimitPace p) => p.state == LimitState.over ? q.dangerInk : p.state == LimitState.attention ? QColors.gold : QColors.primary;

    return [
      Row(children: [
        IconButton(tooltip: 'Mês anterior', onPressed: () => setState(() => _month = addMonths(month, -1)), icon: const QIcon('voltar', size: 22)),
        Expanded(child: Semantics(header: true, child: Text(monthTitle(month), textAlign: TextAlign.center, style: context.t.titleMedium))),
        IconButton(
          tooltip: 'Próximo mês',
          onPressed: current ? null : () => setState(() => _month = addMonths(month, 1)),
          icon: Opacity(opacity: current ? .3 : 1, child: const QIcon('avancar', size: 22)),
        ),
      ]),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Gasto registrado', style: context.t.bodyMedium),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MoneyText(s.spent, hidden: hide, style: context.t.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Recebido registrado', style: context.t.bodyMedium),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: MoneyText(s.income, hidden: hide, style: context.t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: q.okInk))),
              ]),
            ),
          ]),
          if (current && s.pendingExpenses + s.pendingIncome > 0) ...[
            const SizedBox(height: 8),
            Text('Previsto e ainda não confirmado: ${m(s.pendingExpenses)} em gastos e ${m(s.pendingIncome)} em receitas.', style: context.t.bodySmall),
          ],
          if (s.transfers + s.cardPayments > 0)
            Text('Fora do total: ${m(s.transfers)} entre contas suas e ${m(s.cardPayments)} em faturas (as compras já contam).', style: context.t.bodySmall),
          if (s.debtPayments > 0) Text('O gasto inclui ${m(s.debtPayments)} em pagamentos registrados em Dívidas.', style: context.t.bodySmall),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: TextButton(onPressed: () => shell.push(EntriesPage(month: month)), child: const Text('Ver lançamentos'))),
            Expanded(child: TextButton(onPressed: () => shell.push(const CategoriesPage()), child: const Text('Categorias e limites'))),
          ]),
          if (current) SizedBox(width: double.infinity, child: TextButton(onPressed: () => shell.push(const MoneyPage()), child: const Text('Quanto posso gastar até o próximo recebimento?'))),
        ]),
      ),
      if (empty)
        EmptyState(
          icon: 'orcamento',
          title: current ? 'Registre seus gastos do mês' : 'Nada registrado neste mês',
          text: 'Mercado, transporte, contas, Pix e cartão. Com os registros, o Quita mostra para onde o dinheiro vai e avisa antes de apertar.',
          action: current ? 'Novo lançamento' : null,
          onAction: current ? () => shell.push(const EntryFormPage()) : null,
        ),
      for (final p in warn)
        QCard(
          borderColor: barColor(p).withValues(alpha: .6),
          onTap: () => shell.push(EntriesPage(month: month, categoryId: p.categoryId)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QIcon(p.state == LimitState.over ? 'alerta' : 'energia', size: 26, color: barColor(p)),
            const SizedBox(width: 12),
            Expanded(child: Text(hide ? 'Uma categoria pede atenção. Desligue o modo discreto para ver os valores.' : limitMessage(p, st.category(p.categoryId)?.name ?? '', brl), style: context.t.bodyMedium)),
          ]),
        ),
      if (cats.isNotEmpty) ...[
        const SectionTitle('Por categoria'),
        QCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final c in cats)
              InkWell(
                onTap: () => shell.push(EntriesPage(month: month, categoryId: c.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    IconTile(c.icon, size: 40, color: limited[c.id] == null ? QColors.primary : barColor(limited[c.id]!)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(c.name, style: context.t.titleSmall?.copyWith(fontSize: 14))),
                          Text(m(s.spentBy[c.id] ?? 0), style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                        ]),
                        if (limited[c.id] case final p?) ...[
                          const SizedBox(height: 6),
                          QProgressBar(value: p.used.clamp(0, 1).toDouble(), color: barColor(p), label: 'Uso do limite de ${c.name}'),
                          const SizedBox(height: 4),
                          Text(p.state == LimitState.over ? 'Passou ${m(-p.available)} do limite de ${m(p.limit)}' : 'Restam ${m(p.available)} de ${m(p.limit)}', style: context.t.bodySmall),
                        ],
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ],
      if (current) ...[
        SectionTitle('Recorrentes', trailing: TextButton(onPressed: () => shell.push(const RecurringPage()), child: const Text('Gerenciar'))),
        if (pending.isEmpty)
          Text(st.ledger.recurring.isEmpty ? 'Cadastre aluguel, contas e salário para prever o mês.' : 'Todos os recorrentes deste mês já foram confirmados.', style: context.t.bodySmall)
        else
          QCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final o in pending.take(4))
                ActionRow(
                  icon: st.category(o.recurring.categoryId)?.icon ?? 'mais',
                  title: o.recurring.description,
                  subtitle: '${dayMonth(o.date)} · ${o.date.isBefore(DateTime(st.now.year, st.now.month, st.now.day)) ? 'venceu, a confirmar' : 'a confirmar'}',
                  trailing: Text(m(o.recurring.amount), style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                  onTap: () => shell.push(EntryFormPage(confirm: o.recurring, on: o.date)),
                ),
              if (pending.length > 4) ActionRow(icon: 'mais', title: 'Mais ${pending.length - 4} a confirmar', onTap: () => shell.push(const RecurringPage())),
            ]),
          ),
      ],
      if (!empty) ...[
        const SectionTitle('Comparado aos meses anteriores'),
        QCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!hasPrevious)
              Text('Ainda não há meses anteriores registrados para comparar.', style: context.t.bodyMedium)
            else if (up.isEmpty && down.isEmpty)
              Text(current ? 'Até agora, nenhuma categoria passou da média dos meses anteriores.' : 'Os gastos ficaram parecidos com a média dos meses anteriores.', style: context.t.bodyMedium)
            else ...[
              for (final t in [...up, ...down.take(2)])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(st.category(t.categoryId)?.name ?? '?', style: context.t.titleSmall?.copyWith(fontSize: 14)),
                        Text('${m(t.current)} neste mês · média de ${m(t.average)}', style: context.t.bodySmall),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Text(t.delta > 0 ? '+ ${m(t.delta)}' : '− ${m(-t.delta)}', style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: t.delta > 0 ? q.warnInk : q.okInk)),
                  ]),
                ),
            ],
            const SizedBox(height: 4),
            Text(current ? 'O mês ainda não terminou: a comparação muda até o último dia.' : 'Média dos até 3 meses anteriores com registro.', style: context.t.bodySmall),
          ]),
        ),
      ],
    ];
  }
}

/// Formulário do orçamento. Salvar recalcula todas as telas.
Future<void> showBudgetSheet(BuildContext context) async {
  final st = AppScope.read(context);
  final b = st.budget;
  final inc = TextEditingController(text: centsToInput(b.income)), exp = TextEditingController(text: centsToInput(b.expenses)), res = TextEditingController(text: centsToInput(b.reserve)), plan = TextEditingController(text: centsToInput(b.plan));
  final day = TextEditingController(text: b.incomeDay?.toString() ?? '');
  final form = GlobalKey<FormState>();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      int c(TextEditingController t) => parseCents(t.text) ?? 0;
      final preview = Budget(income: c(inc), expenses: c(exp), reserve: c(res), plan: c(plan));
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          onChanged: () => set(() {}),
          child: ListView(shrinkWrap: true, children: [
            Text('Editar orçamento', style: ctx.t.titleLarge),
            const SizedBox(height: 14),
            FormMoneyField(controller: inc, label: 'Renda mensal líquida', helper: 'Se varia, use um valor que você consegue cumprir. Renda incerta não entra como garantida.'),
            const SizedBox(height: 12),
            TextFormField(
              controller: day,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Dia em que você recebe (opcional)'),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final d = int.tryParse(v!.trim());
                return d == null || d < 1 || d > 31 ? 'Use um dia de 1 a 31.' : null;
              },
            ),
            const SizedBox(height: 12),
            FormMoneyField(controller: exp, label: 'Despesas essenciais', helper: 'Sem as parcelas das dívidas.'),
            const SizedBox(height: 12),
            FormMoneyField(controller: res, label: 'Reserva mensal'),
            const SizedBox(height: 12),
            FormMoneyField(controller: plan, label: 'Valor mensal do plano de dívidas'),
            const SizedBox(height: 12),
            Text('Disponível: ${brl(preview.available)} · margem: ${brl(preview.margin)}', style: ctx.t.labelLarge?.copyWith(color: preview.margin < 0 ? ctx.q.dangerInk : null)),
            if (preview.margin < 0) Text('O plano passa do disponível. Isso tira dinheiro do essencial ou da reserva.', style: TextStyle(fontFamily: 'PlusJakartaSans', color: ctx.q.dangerInk)),
            const SizedBox(height: 8),
            TextButton(onPressed: () => set(() => plan.text = centsToInput(preview.available)), child: const Text('Usar o disponível no plano')),
            ReplanCard(before: b, after: preview, onUsePlan: (v) => set(() => plan.text = centsToInput(v))),
            const SizedBox(height: 8),
            PrimaryButton('Salvar orçamento', onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            }),
          ]),
        ),
      );
    }),
  );
  if (ok != true || !context.mounted) return;
  await st.setBudget(Budget(income: parseCents(inc.text)!, expenses: parseCents(exp.text)!, reserve: parseCents(res.text)!, plan: parseCents(plan.text)!, incomeDay: int.tryParse(day.text.trim())));
  if (context.mounted) toast(context, 'Orçamento salvo. Plano e telas recalculados.');
}

