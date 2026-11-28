import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import 'entry_form_page.dart';

/// Gastos e receitas previstos (mensais, quinzenais, semanais) e contas a pagar com data.
/// Viram lançamento só quando a pessoa confirma.
class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final l = st.ledger;
    final hide = st.privacy;
    final month = st.currentMonth;
    final pending = {for (final o in pendingIn(l, month).reversed) o.recurring.id: o.date};
    Widget row(Recurring r) {
      final next = pending[r.id];
      final done = r.freq == Freq.once ? l.entries.any((e) => e.active && e.recurringId == r.id) : null;
      return ActionRow(
        icon: st.category(r.categoryId)?.icon ?? 'mais',
        iconColor: r.active && done != true ? null : context.q.muted,
        title: r.description,
        subtitle: [
          r.when,
          st.category(r.categoryId)?.name ?? '?',
          if (!r.active)
            'pausado'
          else if (done == true)
            'pago'
          else if (next != null)
            'a confirmar (${next.day.toString().padLeft(2, '0')}/${next.month.toString().padLeft(2, '0')})'
          else if (r.freq != Freq.once)
            'em dia neste mês',
        ].join(' · '),
        trailing: Text(hide ? r'R$ ••••' : brl(r.amount), style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
        onTap: () => r.active && next != null ? _pendingChoice(context, r, next) : showRecurringSheet(context, r),
      );
    }

    List<Recurring> by(bool Function(Recurring) f) => l.recurring.where(f).toList()..sort((a, b) => (a.date ?? '').compareTo(b.date ?? '') != 0 ? (a.date ?? '').compareTo(b.date ?? '') : a.day.compareTo(b.day));
    final income = by((r) => r.kind == EntryKind.income);
    final expense = by((r) => r.kind == EntryKind.expense && r.freq != Freq.once);
    final bills = by((r) => r.kind == EntryKind.expense && r.freq == Freq.once);
    return QPage(
      waves: false,
      header: const SubHeader('Recorrentes e contas', subtitle: 'Previstos. Só contam como reais quando você confirma.'),
      children: [
        if (l.recurring.isEmpty)
          const EmptyState(icon: 'calendario', title: 'Nada previsto ainda', text: 'Salário, aluguel, internet, assinaturas e contas com data ajudam a saber quanto dá para gastar até o próximo recebimento.'),
        if (income.isNotEmpty) ...[const SectionTitle('Receitas'), QCard(padding: EdgeInsets.zero, child: Column(children: [for (final r in income) row(r)]))],
        if (expense.isNotEmpty) ...[const SectionTitle('Gastos'), QCard(padding: EdgeInsets.zero, child: Column(children: [for (final r in expense) row(r)]))],
        if (bills.isNotEmpty) ...[const SectionTitle('Contas a pagar'), QCard(padding: EdgeInsets.zero, child: Column(children: [for (final r in bills) row(r)]))],
        Row(children: [
          Expanded(child: SecondaryButton('Recorrente', icon: 'adicionar', onPressed: () => showRecurringSheet(context, null))),
          const SizedBox(width: 10),
          Expanded(child: SecondaryButton('Conta a pagar', icon: 'adicionar', onPressed: () => showRecurringSheet(context, null, initial: Freq.once))),
        ]),
        Text('Renda variável (bicos, comissões) não precisa de recorrente: registre como receita quando receber. Previsão de renda nunca entra como dinheiro garantido.', style: context.t.bodySmall),
      ],
    );
  }
}

/// Ocorrência a confirmar: confirmar agora (vira lançamento) ou editar.
Future<void> _pendingChoice(BuildContext context, Recurring r, DateTime on) async {
  final shell = ShellScope.of(context);
  final c = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(r.description, style: ctx.t.titleLarge),
        const SizedBox(height: 12),
        PrimaryButton(r.kind == EntryKind.income ? 'Confirmar que recebi' : 'Confirmar que paguei', icon: 'check', onPressed: () => Navigator.pop(ctx, 'confirm')),
        const SizedBox(height: 8),
        SecondaryButton('Editar', icon: 'editar', onPressed: () => Navigator.pop(ctx, 'edit')),
      ]),
    ),
  );
  if (!context.mounted) return;
  if (c == 'confirm') shell.push(EntryFormPage(confirm: r, on: on));
  if (c == 'edit') await showRecurringSheet(context, r);
}

Future<void> showRecurringSheet(BuildContext context, Recurring? r, {Freq initial = Freq.monthly}) async {
  final st = AppScope.read(context);
  var kind = r?.kind ?? EntryKind.expense;
  var freq = r?.freq ?? initial;
  final desc = TextEditingController(text: r?.description ?? '');
  final amount = TextEditingController(text: r == null ? '' : centsToInput(r.amount));
  final day = TextEditingController(text: r == null || r.freq == Freq.weekly ? '' : r.day.toString());
  final day2 = TextEditingController(text: r?.day2?.toString() ?? '');
  var weekday = r != null && r.freq == Freq.weekly ? r.day : 5;
  var date = r?.date != null ? parseIso(r!.date!) : DateTime(st.now.year, st.now.month, st.now.day).add(const Duration(days: 7));
  var cat = r?.categoryId;
  var method = r?.method ?? PayMethod.debit;
  var active = r?.active ?? true;
  final form = GlobalKey<FormState>();
  String? dayCheck(String? v) {
    final d = int.tryParse((v ?? '').trim());
    return d == null || d < 1 || d > 31 ? 'Use um dia de 1 a 31.' : null;
  }

  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      if (freq == Freq.once) kind = EntryKind.expense;
      final cats = kind == EntryKind.income ? st.ledger.incomeCategories : st.ledger.expenseCategories;
      if (cat != null && !cats.any((c) => c.id == cat)) cat = null;
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: ListView(shrinkWrap: true, children: [
            Text(r == null ? (freq == Freq.once ? 'Nova conta a pagar' : 'Novo recorrente') : 'Editar ${r.description}', style: ctx.t.titleLarge),
            const SizedBox(height: 12),
            if (r == null && freq != Freq.once) ...[
              QSegmented<EntryKind>(options: const [(EntryKind.expense, 'Gasto'), (EntryKind.income, 'Receita')], value: kind, onChanged: (v) => set(() => kind = v)),
              const SizedBox(height: 12),
            ],
            if (freq != Freq.once || r != null) ...[
              QSegmented<Freq>(
                options: [for (final f in Freq.values) if (kind == EntryKind.expense || f != Freq.once) (f, freqLabel(f))],
                value: freq,
                onChanged: (v) => set(() => freq = v),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: desc,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Descrição', hintText: freq == Freq.once ? 'Ex.: Fatura de dezembro, IPVA' : 'Ex.: Aluguel, Internet, Salário'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Dê um nome.' : null,
            ),
            FormMoneyField(controller: amount, label: freq == Freq.once ? 'Valor' : 'Valor previsto', allowZero: false),
            const SizedBox(height: 12),
            switch (freq) {
              Freq.monthly => TextFormField(
                  controller: day,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Dia do mês', helperText: 'Dias 29 a 31 valem o último dia dos meses menores.'),
                  validator: dayCheck,
                ),
              Freq.biweekly => Row(children: [
                  Expanded(child: TextFormField(controller: day, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Primeiro dia'), validator: dayCheck)),
                  const SizedBox(width: 10),
                  Expanded(child: TextFormField(controller: day2, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Segundo dia'), validator: dayCheck)),
                ]),
              Freq.weekly => DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: weekday,
                  decoration: const InputDecoration(labelText: 'Dia da semana'),
                  items: [for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text(weekdays[i - 1]))],
                  onChanged: (v) => set(() => weekday = v ?? weekday),
                ),
              Freq.once => DateField(label: 'Vence em', value: date, first: DateTime(st.now.year - 1), last: DateTime(st.now.year + 3), onChanged: (d) => set(() => date = d)),
            },
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('rc-$kind'),
              initialValue: cat,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoria'),
              items: [for (final c in cats) DropdownMenuItem(value: c.id, child: Text(c.name))],
              validator: (v) => v == null ? 'Escolha uma categoria.' : null,
              onChanged: (v) => set(() => cat = v),
            ),
            if (kind == EntryKind.expense) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<PayMethod>(
                isExpanded: true,
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Como paga'),
                items: [for (final m in PayMethod.values) DropdownMenuItem(value: m, child: Text(payMethodLabel(m)))],
                onChanged: (v) => set(() => method = v ?? method),
              ),
            ],
            if (r != null) SwitchListTile(contentPadding: EdgeInsets.zero, value: active, title: const Text('Ativo'), subtitle: const Text('Pausado não aparece como previsto.'), onChanged: (v) => set(() => active = v)),
            const SizedBox(height: 16),
            PrimaryButton('Salvar', onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
            }),
            if (r != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text('Excluir', style: TextStyle(color: ctx.q.dangerInk))),
          ]),
        ),
      );
    }),
  );
  if (!context.mounted || action == null) return;
  if (action == 'delete') {
    final ok = await confirmSheet(context, title: 'Excluir ${r!.description}?', text: 'Os lançamentos já confirmados continuam. Ele só deixa de aparecer como previsto.', confirm: 'Excluir', danger: true);
    if (!ok) return;
    await st.deleteRecurring(r);
    if (context.mounted) toast(context, '${r.description} excluído.');
    return;
  }
  final v = parseCents(amount.text)!;
  final d = switch (freq) { Freq.weekly => weekday, Freq.once => date.day, _ => int.parse(day.text.trim()) };
  final d2 = freq == Freq.biweekly ? int.parse(day2.text.trim()) : null;
  final iso = freq == Freq.once ? isoDate(date) : null;
  if (r == null) {
    await st.addRecurring(kind: kind, description: desc.text, categoryId: cat!, amount: v, day: d, method: method, freq: freq, day2: d2, date: iso);
  } else {
    await st.editRecurring(r, description: desc.text, categoryId: cat!, amount: v, day: d, method: method, active: active, freq: freq, day2: d2, date: iso);
  }
  if (context.mounted) toast(context, freq == Freq.once ? 'Conta a pagar salva.' : 'Recorrente salvo.');
}
