import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import 'entry_form_page.dart';

/// Lançamentos do mês, todos ou de uma categoria. Na categoria, mostra e ajusta o limite.
class EntriesPage extends StatelessWidget {
  const EntriesPage({super.key, required this.month, this.categoryId});
  final String month;
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final l = st.ledger;
    final hide = st.privacy;
    String m(int c) => hide ? r'R$ ••••' : brl(c);
    final cat = categoryId == null ? null : st.category(categoryId!);
    final list = st.entriesIn(month, categoryId: categoryId);
    final earlier = st.earlierInstallmentsIn(month).where((e) => categoryId == null || e.splits.any((s) => s.categoryId == categoryId)).toList();
    final s = st.summary(month);
    final limit = categoryId == null ? null : st.limitOf(categoryId!);
    final spent = categoryId == null ? s.spent : (cat?.income == true ? s.incomeBy[categoryId] : s.spentBy[categoryId]) ?? 0;
    final pace = limit == null ? null : limitPace(categoryId!, limit, spent, st.now, month);
    final q = context.q;

    /// Valor que o lançamento tem nesta lista (na categoria, só a parte dela; parcelado, a parcela do mês).
    int shown(Entry e) {
      if (!e.counts) return e.amount;
      final parts = splitsInMonth(e, month).where((x) => categoryId == null || x.categoryId == categoryId);
      return parts.fold(0, (a, x) => a + x.amount);
    }

    String subtitle(Entry e) {
      final bits = <String>[brDate(e.date)];
      if (e.kind == EntryKind.expense) bits.add(payMethodLabel(e.method));
      if (e.installments > 1) {
        final i = (monthStart(month).year - monthStart(e.month).year) * 12 + monthStart(month).month - monthStart(e.month).month + 1;
        bits.add('parcela $i de ${e.installments}');
      }
      if (e.counts && categoryId == null) bits.add(e.splits.map((x) => st.category(x.categoryId)?.name ?? '?').join(' + '));
      if (!e.counts) bits.add('fora do total');
      if (e.recurringId != null) bits.add('recorrente');
      return bits.join(' · ');
    }

    Widget tile(Entry e) => ActionRow(
          icon: entryIcon(e, l),
          iconColor: e.kind == EntryKind.income ? QColors.primary : e.counts ? null : q.muted,
          title: e.description.isNotEmpty ? e.description : (e.counts ? st.category(e.splits.first.categoryId)?.name ?? 'Lançamento' : entryKindLabel(e.kind)),
          subtitle: subtitle(e),
          trailing: Text('${e.kind == EntryKind.income ? '+ ' : ''}${m(shown(e))}',
              style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: e.kind == EntryKind.income ? q.okInk : e.counts ? null : q.muted)),
          onTap: () => shell.push(EntryFormPage(entry: e)),
        );

    return QPage(
      waves: false,
      header: SubHeader(cat?.name ?? 'Lançamentos', subtitle: monthTitle(month)),
      floating: FloatingActionButton(
        onPressed: () => shell.push(EntryFormPage(kind: cat?.income == true ? EntryKind.income : EntryKind.expense)),
        tooltip: 'Novo lançamento',
        backgroundColor: QColors.accent,
        shape: const CircleBorder(),
        child: const QIcon('adicionar', size: 28, color: QColors.background),
      ),
      children: [
        if (cat != null && !cat.income)
          QCard(
            borderColor: pace == null ? null : pace.state == LimitState.over ? q.dangerInk.withValues(alpha: .6) : pace.state == LimitState.attention ? QColors.gold.withValues(alpha: .6) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KeyValueRow('Gasto no mês', m(spent), strong: true),
              if (pace != null) ...[
                KeyValueRow('Limite', m(pace.limit)),
                const SizedBox(height: 6),
                QProgressBar(value: pace.used.clamp(0, 1).toDouble(), color: pace.state == LimitState.over ? q.dangerInk : pace.state == LimitState.attention ? QColors.gold : QColors.primary, label: 'Uso do limite de ${cat.name}'),
                const SizedBox(height: 8),
                Text(hide ? 'Desligue o modo discreto para ver os valores.' : limitMessage(pace, cat.name, brl), style: context.t.bodyMedium),
              ] else
                Text('Sem limite. Um limite mensal ajuda a perceber cedo quando o gasto acelera.', style: context.t.bodySmall),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => showLimitSheet(context, cat), child: Text(limit == null ? 'Definir limite' : 'Mudar limite'))),
              if (categoryId == debtCategoryId && s.debtPayments > 0)
                Text('Inclui ${m(s.debtPayments)} em pagamentos registrados em Dívidas.', style: context.t.bodySmall),
            ]),
          ),
        if (cat == null)
          QCard(
            child: Column(children: [
              KeyValueRow('Recebido', m(s.income), color: q.okInk),
              KeyValueRow('Gasto', m(s.spent), strong: true),
              if (s.transfers + s.cardPayments > 0) KeyValueRow('Fora do total (entre contas e faturas)', m(s.transfers + s.cardPayments), color: q.muted),
            ]),
          ),
        if (list.isEmpty && earlier.isEmpty && !(categoryId == debtCategoryId && s.debtPayments > 0))
          EmptyState(icon: 'orcamento', title: 'Nada registrado neste mês', text: 'Registre gastos e receitas para ver para onde o dinheiro vai.', action: 'Novo lançamento', onAction: () => shell.push(const EntryFormPage())),
        if (list.isNotEmpty) QCard(padding: EdgeInsets.zero, child: Column(children: [for (final e in list) tile(e)])),
        if (earlier.isNotEmpty) ...[
          const SectionTitle('Parcelas de compras anteriores'),
          QCard(padding: EdgeInsets.zero, child: Column(children: [for (final e in earlier) tile(e)])),
        ],
      ],
    );
  }
}

/// Define, muda ou tira o limite mensal de uma categoria.
Future<void> showLimitSheet(BuildContext context, Category c) async {
  final st = AppScope.read(context);
  final current = st.limitOf(c.id);
  final ctrl = TextEditingController(text: current == null ? '' : centsToInput(current));
  final form = GlobalKey<FormState>();
  final avg = st.trendsIn(st.currentMonth).where((t) => t.categoryId == c.id).firstOrNull;
  final r = await showModalBottomSheet<int?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Limite de ${c.name}', style: ctx.t.titleLarge),
          const SizedBox(height: 12),
          FormMoneyField(
            controller: ctrl,
            label: 'Limite por mês',
            allowZero: false,
            helper: avg != null && avg.monthsUsed > 0 && !st.privacy ? 'Média dos últimos meses: ${brl(avg.average)}.' : 'Um valor que você consegue cumprir.',
          ),
          const SizedBox(height: 16),
          PrimaryButton('Salvar limite', onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, parseCents(ctrl.text));
          }),
          if (current != null) ...[
            const SizedBox(height: 8),
            SecondaryButton('Tirar o limite', onPressed: () => Navigator.pop(ctx, 0)),
          ],
        ]),
      ),
    ),
  );
  if (r == null) return;
  await st.setLimit(c.id, r);
  if (context.mounted) toast(context, r == 0 ? 'Limite de ${c.name} removido.' : 'Limite de ${c.name}: ${brl(r)} por mês.');
}
