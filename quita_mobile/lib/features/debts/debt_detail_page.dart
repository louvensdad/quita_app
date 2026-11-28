import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/engine.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../negotiate/negotiate_page.dart';
import '../simulate/simulate_page.dart';
import 'debt_form_page.dart';
import 'debts_page.dart';

/// Detalhe da dívida: saldo informado ou confirmado, taxa, parcela, vencimento, histórico e ações.
class DebtDetailPage extends StatelessWidget {
  const DebtDetailPage({super.key, required this.debtId});
  final int debtId;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final d = st.debtById(debtId);
    if (d == null) return QPage(header: const SubHeader('Dívida'), children: const [EmptyState(icon: 'dividas', title: 'Dívida removida', text: 'Ela não está mais na sua lista.')]);
    final q = context.q;
    final shell = ShellScope.of(context);
    final s = st.statusOf(d);
    final paid = paidFor(st.history, d.id);
    final diag = d.open ? diagnose([d.toEngine()]).first : null;
    final ev = st.sim.events.where((e) => e.id == d.id).firstOrNull;
    final hist = st.historyFor(d.id);
    final hide = st.privacy;

    return QPage(
      header: SubHeader(d.name),
      children: [
        Column(children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: QColors.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(18)),
            child: Text(initialsOf(d.name), style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, fontSize: 20, color: q.accentInk)),
          ),
          const SizedBox(height: 8),
          MoneyText(d.balance, hidden: hide, style: context.t.displaySmall),
          Text(d.confirmedAt == null ? 'Saldo informado, sem confirmação' : 'Saldo confirmado em ${brDate(d.confirmedAt!)}', style: context.t.bodyMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
            StatusChip(s == DebtStatus.paid ? 'Quitada' : s == DebtStatus.late ? 'Atrasada' : 'Em dia', tone: s == DebtStatus.late ? ChipTone.danger : ChipTone.ok),
            if (d.essential) const StatusChip('Essencial em risco', tone: ChipTone.warn, icon: 'alerta'),
            if (d.rate == null) const StatusChip('Taxa não informada', tone: ChipTone.warn),
          ]),
        ]),
        QCard(
          padding: EdgeInsets.zero,
          child: IntrinsicHeight(
            child: Row(children: [
              _Stat('Taxa', d.rate == null ? '—' : '${pct(d.rate!)} ao mês'),
              VerticalDivider(color: q.stroke, width: 1),
              _Stat('Parcela', hide ? '••••' : brl(d.minimum)),
              VerticalDivider(color: q.stroke, width: 1),
              _Stat('Vencimento', d.dueDay == null ? '—' : 'Dia ${d.dueDay}'),
            ]),
          ),
        ),
        if (paid > 0)
          Row(children: [
            Expanded(child: QProgressBar(value: paid / (paid + d.balance), label: 'Pago desta dívida')),
            const SizedBox(width: 10),
            Text('${(paid / (paid + d.balance) * 100).round()}% pago', style: context.t.labelLarge),
          ]),
        Row(children: [
          Expanded(child: QCard(child: _Mini('Juros estimados por mês', diag == null ? '—' : !diag.rateKnown ? '—' : hide ? '••••' : brl(diag.monthlyInterest), diag?.rateKnown == true ? 'sobre o saldo atual' : 'informe a taxa'))),
          const SizedBox(width: 10),
          Expanded(child: QCard(child: _Mini('Quitação prevista', !d.open ? 'Quitada' : ev == null ? 'Sem previsão' : ev.month == 0 ? 'Agora' : endLabel(ev.month, st.now), 'no plano atual'))),
        ]),
        if (diag != null && diag.rateKnown && !diag.minimumCoversInterest)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: q.warnBg, borderRadius: BorderRadius.circular(16)),
            child: Text('Os juros passam da parcela. Pagando só ${brl(d.minimum)}, o saldo não cai. É um bom candidato a negociação ou a um pagamento maior.', style: TextStyle(fontFamily: 'PlusJakartaSans', color: q.warnInk)),
          ),
        const SectionTitle('Ações'),
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            if (d.open) ActionRow(icon: 'check', title: 'Registrar pagamento', subtitle: 'Anote o que você pagou. Não faz transferência.', onTap: () => showPaySheet(context, d)),
            if (d.open) ActionRow(icon: 'negociar', title: 'Renegociar', onTap: () => shell.pushMore(NegotiatePage(debtId: d.id))),
            if (d.open) ActionRow(icon: 'simular', title: 'Simular quitação', onTap: () => shell.pushMore(const SimulatePage())),
            ActionRow(icon: 'editar', title: 'Editar dívida', onTap: () => shell.push(DebtFormPage(debt: d))),
            if (d.open) ActionRow(icon: 'configuracoes', title: 'Corrigir saldo', subtitle: 'Valor informado pelo credor. Não é pagamento.', onTap: () => showAdjustSheet(context, d)),
            if (d.open)
              ActionRow(icon: 'escudo', title: 'Confirmar saldo', subtitle: d.confirmedAt == null ? 'Marque quando conferir com o credor.' : 'Última confirmação em ${brDate(d.confirmedAt!)}', onTap: () async {
                await st.confirmBalance(d);
                if (context.mounted) toast(context, 'Saldo marcado como confirmado hoje.');
              }),
          ]),
        ),
        const SectionTitle('Histórico'),
        if (hist.isEmpty) Text('Nenhum registro ainda. Pagamentos e correções aparecem aqui.', style: context.t.bodyMedium),
        if (hist.isNotEmpty)
          QCard(
            padding: EdgeInsets.zero,
            child: Column(children: [for (final m in hist) _MoveRow(m)]),
          ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: q.dangerInk, side: BorderSide(color: q.dangerInk.withValues(alpha: .5))),
          onPressed: () async {
            final ok = await confirmSheet(context, title: 'Excluir ${d.name}?', text: 'A dívida sai da lista e do plano. O histórico de pagamentos dela continua guardado neste aparelho.', confirm: 'Excluir dívida', danger: true);
            if (!ok || !context.mounted) return;
            await st.deleteDebt(d);
            if (context.mounted) {
              Navigator.pop(context);
              toast(context, 'Dívida excluída.');
            }
          },
          child: const Text('Excluir dívida'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: context.t.labelMedium), const SizedBox(height: 4), Text(value, style: context.t.titleSmall?.copyWith(fontWeight: FontWeight.w800))]),
        ),
      );
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value, this.hint);
  final String label, value, hint;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: context.t.labelMedium),
        const SizedBox(height: 4),
        Text(value, style: context.t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        Text(hint, style: context.t.bodySmall),
      ]);
}

class _MoveRow extends StatelessWidget {
  const _MoveRow(this.m);
  final Movement m;
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final label = switch (m.kind) {
      MoveKind.payment => m.reversed ? 'Pagamento registrado, desfeito' : 'Pagamento registrado',
      MoveKind.adjustment => m.reversed ? 'Correção de saldo, desfeita' : 'Correção de saldo (não é pagamento)',
      MoveKind.reversal => 'Desfazer de um registro anterior',
    };
    final amount = m.kind == MoveKind.adjustment ? '${m.amount > 0 ? '+' : '−'} ${brl(m.amount.abs())}' : brl(m.amount);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        IconTile(m.kind == MoveKind.payment ? 'check' : m.kind == MoveKind.adjustment ? 'editar' : 'voltar', size: 36, color: m.reversed ? q.muted : null),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(brDate(m.date), style: context.t.titleSmall?.copyWith(fontSize: 14)),
            Text(m.note == null ? label : '$label · ${m.note}', style: context.t.bodySmall),
          ]),
        ),
        Text(st.privacy ? '••••' : amount, style: context.t.labelLarge?.copyWith(decoration: m.reversed ? TextDecoration.lineThrough : null, color: m.kind == MoveKind.payment && !m.reversed ? q.okInk : null)),
        if (!m.reversed && m.kind != MoveKind.reversal)
          TextButton(
            onPressed: () async {
              final ok = await confirmSheet(context, title: 'Desfazer este registro?', text: 'O saldo volta ao valor anterior. O registro original fica no histórico, marcado como desfeito.', confirm: 'Desfazer');
              if (ok) await st.undo(m);
            },
            child: const Text('Desfazer'),
          ),
      ]),
    );
  }
}

/// Registro de pagamento: valor (até o saldo), data (não futura), observação e confirmação. Permite desfazer.
Future<void> showPaySheet(BuildContext context, Debt d) async {
  final st = AppScope.read(context);
  final first = st.sim.firstMonth?.payments[d.id];
  final amount = TextEditingController(text: centsToInput(first != null && first > 0 ? first : (d.minimum < d.balance ? d.minimum : d.balance)));
  final note = TextEditingController();
  var date = st.now;
  final form = GlobalKey<FormState>();
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Registrar pagamento', style: ctx.t.titleLarge),
              const SizedBox(height: 4),
              Text('${d.name} · saldo ${brl(d.balance)}. Isto anota um pagamento feito fora do app. Não faz transferência nem prova o pagamento ao credor.', style: ctx.t.bodyMedium),
              const SizedBox(height: 16),
              FormMoneyField(controller: amount, label: 'Valor pago', allowZero: false, max: d.balance),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  final p = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(st.now.year - 2), lastDate: st.now, helpText: 'Data do pagamento');
                  if (p != null) set(() => date = p);
                },
                child: Text('Data do pagamento: ${brDate(isoDate(date))}'),
              ),
              const SizedBox(height: 12),
              TextField(controller: note, maxLength: 120, decoration: const InputDecoration(labelText: 'Observação (opcional)')),
              const SizedBox(height: 8),
              PrimaryButton('Confirmar registro', icon: 'check', onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              }),
            ]),
          ),
        ),
      ),
    ),
  );
  if (res != true || !context.mounted) return;
  final m = await st.registerPayment(d, parseCents(amount.text)!, isoDate(date), note: note.text.trim().isEmpty ? null : note.text.trim());
  HapticFeedback.lightImpact();
  if (context.mounted) toast(context, 'Pagamento de ${brl(m.amount)} registrado.', actionLabel: 'Desfazer', onAction: () => st.undo(m));
}

/// Correção de saldo informada pelo credor. Não é pagamento.
Future<void> showAdjustSheet(BuildContext context, Debt d) async {
  final st = AppScope.read(context);
  final c = TextEditingController(text: centsToInput(d.balance));
  final form = GlobalKey<FormState>();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Corrigir saldo', style: ctx.t.titleLarge),
          const SizedBox(height: 4),
          Text('Use quando o credor informar um saldo diferente, por exemplo por juros ou correção. Isto não é um pagamento.', style: ctx.t.bodyMedium),
          const SizedBox(height: 16),
          FormMoneyField(controller: c, label: 'Novo saldo de ${d.name}', helper: 'Saldo cadastrado: ${brl(d.balance)}'),
          const SizedBox(height: 12),
          PrimaryButton('Registrar correção', onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, true);
          }),
        ]),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final nb = parseCents(c.text)!;
  if (nb == d.balance) return;
  await st.adjustBalance(d, nb, note: 'Informado pelo credor');
  if (context.mounted) toast(context, 'Saldo corrigido. A correção ficou no histórico.');
}

