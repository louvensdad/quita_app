import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../data/app_state.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import 'debt_detail_page.dart';
import 'debt_form_page.dart';

enum DebtFilter { all, ok, late, paid, unconfirmed }

const _filterLabels = {DebtFilter.all: 'Todas', DebtFilter.ok: 'Em dia', DebtFilter.late: 'Atrasadas', DebtFilter.paid: 'Quitadas', DebtFilter.unconfirmed: 'Sem confirmação'};

bool matches(AppState st, Debt d, DebtFilter f) => switch (f) {
      DebtFilter.all => true,
      DebtFilter.paid => !d.open,
      DebtFilter.unconfirmed => d.open && d.confirmedAt == null,
      DebtFilter.ok => st.statusOf(d) == DebtStatus.ok,
      DebtFilter.late => st.statusOf(d) == DebtStatus.late,
    };

class DebtsPage extends StatefulWidget {
  const DebtsPage({super.key});
  @override
  State<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends State<DebtsPage> {
  DebtFilter _f = DebtFilter.all;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final list = st.debts.where((d) => matches(st, d, _f)).toList()..sort((a, b) => (a.open ? 0 : 1) - (b.open ? 0 : 1));
    final prog = st.progress;
    return QPage(
      header: const QuitaAppBar(),
      floating: FloatingActionButton.large(
        onPressed: () => shell.push(const DebtFormPage()),
        tooltip: 'Nova dívida',
        backgroundColor: QColors.accent,
        foregroundColor: QColors.background,
        shape: const CircleBorder(),
        child: const QIcon('adicionar', size: 34, color: QColors.background),
      ),
      children: [
        const PageTitle('Dívidas', subtitle: 'Organize, acompanhe e quite suas dívidas.', icon: 'dividas'),
        QuitaHeroCard(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total em aberto', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFCFE0D6))),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MoneyText(st.totalOpen, hidden: st.privacy, style: context.t.displaySmall?.copyWith(color: QColors.text, fontSize: 30))),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: QColors.accent.withValues(alpha: .14), borderRadius: BorderRadius.circular(24), border: Border.all(color: QColors.accent.withValues(alpha: .35))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const QIcon('dividas', size: 18, color: QColors.accent),
                    const SizedBox(width: 6),
                    Flexible(child: Text('${st.openDebts.length} ${st.openDebts.length == 1 ? 'dívida ativa' : 'dívidas ativas'}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: QColors.accent))),
                  ]),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            ProgressRing(percent: prog, caption: 'pago', onDark: true, size: 100),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in DebtFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  selected: _f == f,
                  onSelected: (_) => setState(() => _f = f),
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  side: BorderSide(color: _f == f ? q.ctaBg : q.stroke),
                  selectedColor: q.ctaBg,
                  backgroundColor: q.surface,
                  avatar: f == DebtFilter.late ? Container(width: 8, height: 8, decoration: const BoxDecoration(color: QColors.error, shape: BoxShape.circle)) : f == DebtFilter.paid ? Container(width: 8, height: 8, decoration: const BoxDecoration(color: QColors.primary, shape: BoxShape.circle)) : null,
                  label: Text('${_filterLabels[f]} (${st.debts.where((d) => matches(st, d, f)).length})', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, color: _f == f ? q.ctaInk : q.text)),
                ),
              ),
          ]),
        ),
        Text('Parcelas somam ${st.privacy ? r'R$ ••••' : brl(st.minimums)} por mês.', style: context.t.bodyMedium),
        if (list.isEmpty)
          _f == DebtFilter.all
              ? EmptyState(icon: 'dividas', title: 'Um lugar para organizar tudo', text: 'Adicione suas dívidas, uma de cada vez. Sem pressa.', action: 'Adicionar a primeira', onAction: () => shell.push(const DebtFormPage()))
              : const EmptyState(icon: 'dividas', title: 'Nenhuma dívida neste filtro', text: 'Escolha outro filtro para ver as demais.'),
        for (final d in list) DebtCard(debt: d, onTap: () => shell.push(DebtDetailPage(debtId: d.id))),
        const SizedBox(height: 72),
      ],
    );
  }
}

class DebtCard extends StatelessWidget {
  const DebtCard({super.key, required this.debt, required this.onTap});
  final Debt debt;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final s = st.statusOf(debt);
    final paid = paidFor(st.history, debt.id);
    final base = paid + debt.balance;
    final late = s == DebtStatus.late;
    return Semantics(
      button: true,
      label: '${debt.name}. ${s == DebtStatus.paid ? 'Quitada' : late ? 'Atrasada' : 'Em dia'}. Saldo ${st.privacy ? 'oculto' : brl(debt.balance)}.',
      child: QCard(
        onTap: onTap,
        borderColor: late ? QColors.error.withValues(alpha: .6) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: (late ? QColors.error : debt.essential ? QColors.gold : QColors.primary).withValues(alpha: .16), borderRadius: BorderRadius.circular(14)),
              child: s == DebtStatus.paid ? QIcon('check', color: q.okInk) : Text(_initials(debt.name), style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, color: late ? q.dangerInk : debt.essential ? q.warnInk : q.accentInk)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(debt.name, style: context.t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(debt.rate == null ? 'Taxa não informada' : '${pct(debt.rate!)} ao mês', style: context.t.bodyMedium),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              StatusChip(s == DebtStatus.paid ? 'Quitada' : late ? 'Atrasada' : 'Em dia', tone: late ? ChipTone.danger : ChipTone.ok, icon: late ? 'alerta' : 'check'),
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [MoneyText(debt.balance, hidden: st.privacy, style: context.t.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800)), QIcon('avancar', size: 18, color: q.muted)]),
            ]),
          ]),
          const SizedBox(height: 12),
          if (paid > 0 && base > 0) ...[
            Row(children: [
              Expanded(child: QProgressBar(value: paid / base, color: late ? QColors.error : null, label: 'Pago de ${debt.name}')),
              const SizedBox(width: 10),
              Text('${(paid / base * 100).round()}%', style: context.t.labelLarge),
            ]),
            const SizedBox(height: 8),
          ],
          Row(children: [
            Expanded(child: Text('Pago: ${st.privacy ? '••••' : brl(paid)}', style: context.t.bodySmall)),
            Text(debt.dueDay == null ? 'Vencimento não informado' : 'Vence dia ${debt.dueDay}', style: context.t.bodySmall),
          ]),
          if (debt.essential || (debt.open && debt.confirmedAt == null)) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (debt.essential) const StatusChip('Essencial em risco', tone: ChipTone.warn, icon: 'alerta'),
              if (debt.open && debt.confirmedAt == null) const StatusChip('Saldo sem confirmação'),
            ]),
          ],
        ]),
      ),
    );
  }
}

String _initials(String n) => n.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isEmpty ? '' : w[0].toUpperCase()).join();
String initialsOf(String n) => _initials(n);
