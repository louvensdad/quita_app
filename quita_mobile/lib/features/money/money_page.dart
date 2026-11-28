import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/cash.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../budget/categories_page.dart';
import '../budget/entry_form_page.dart';
import '../budget/recurring_page.dart';

String dayMonth(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
String informedAt(String iso) {
  final d = DateTime.parse(iso);
  return '${dayMonth(d)} às ${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';
}

String untilLabel(CashOutlook o) => o.next == null ? 'o fim do mês' : '${weekdaysFull[o.next!.date.weekday - 1]}, ${dayMonth(o.next!.date)}';

/// Quanto dá para gastar até o próximo recebimento sem comprometer contas, parcelas e reserva.
class MoneyPage extends StatefulWidget {
  const MoneyPage({super.key});
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  final _spend = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String m(int c) => hide ? r'R$ ••••' : brl(c);
    final o = st.cashOutlook;
    final spend = parseCents(_spend.text) ?? 0;
    final check = spend > 0 && o.hasBalance ? checkSpend(o, spend) : null;
    final occ = {for (final x in [...pendingIn(st.ledger, st.currentMonth), ...pendingIn(st.ledger, addMonths(st.currentMonth, 1))]) '${x.recurring.id}-${x.date}': x};

    Widget commitment(Commitment c) {
      final pend = occ.values.where((x) => x.recurring.description == c.label && x.date == c.date).firstOrNull;
      return ActionRow(
        icon: switch (c.kind) { CommitKind.bill => 'calendario', CommitKind.debt => 'dividas', CommitKind.reserve => 'guardar', CommitKind.everyday => 'carteira' },
        iconColor: c.overdue ? q.dangerInk : null,
        title: c.label,
        subtitle: c.overdue
            ? 'Venceu ${dayMonth(c.date!)} sem confirmação. Se já pagou, confirme.'
            : c.date != null
                ? 'Até ${dayMonth(c.date!)}'
                : c.kind == CommitKind.reserve
                    ? 'Planejado no orçamento; sai quando você registrar em Guardar'
                    : 'Estimativa',
        trailing: Text(m(c.amount), style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
        onTap: pend != null ? () => shell.push(EntryFormPage(confirm: pend.recurring, on: pend.date)) : null,
      );
    }

    return QPage(
      waves: false,
      header: const SubHeader('Quanto posso gastar?', subtitle: 'O que sobra até o próximo recebimento, depois das contas, parcelas e reserva.'),
      children: [
        if (!o.hasBalance)
          EmptyState(
            icon: 'carteira',
            title: 'Informe quanto você tem hoje',
            text: 'O saldo da conta corrente e o dinheiro em espécie. O Quita não acessa o seu banco: o valor é o que você informar, e você atualiza quando quiser.',
            action: 'Informar saldo',
            onAction: () => showAccountSheet(context, null),
          )
        else ...[
          QuitaHeroCard(
            borderColor: o.available < 0 ? QColors.error.withValues(alpha: .6) : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.available < 0 ? 'Pode faltar até ${untilLabel(o)}' : 'Disponível até ${untilLabel(o)}', style: const TextStyle(color: Color(0xFFCFE0D6), fontWeight: FontWeight.w600)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: MoneyText(o.available.abs(), hidden: hide, style: context.t.displaySmall?.copyWith(color: o.available < 0 ? const Color(0xFFFF8E8A) : QColors.text)),
              ),
              if (o.perDay != null) Text('Cerca de ${m(o.perDay!)} por dia, por ${o.days} ${o.days == 1 ? 'dia' : 'dias'}.', style: const TextStyle(color: Color(0xFFCFE0D6))),
              if (o.available < 0) const Text('O que está nas contas não cobre o que vem antes do recebimento. Veja abaixo o que pesa mais.', style: TextStyle(color: Color(0xFFCFE0D6))),
              const SizedBox(height: 6),
              const Text('Estimativa com os valores informados. Não é garantia.', style: TextStyle(fontSize: 12, color: Color(0xFFABC0B6))),
            ]),
          ),
          QCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KeyValueRow(o.estimated ? 'Saldo nas contas (estimado)' : 'Saldo nas contas (informado)', m(o.known), strong: true),
              Text(
                o.estimated
                    ? 'Informado: ${m(o.informed)}. Os lançamentos registrados depois mudaram a estimativa em ${m(o.known - o.informed)}.'
                    : 'Informado em ${informedAt(o.oldestUpdate!)}.',
                style: context.t.bodySmall,
              ),
              if (o.excluded > 0) Text('Fora do disponível: ${m(o.excluded)} em contas que você marcou para não gastar (como a reserva).', style: context.t.bodySmall),
              const SizedBox(height: 8),
              KeyValueRow('Comprometido até ${o.next == null ? 'o fim do mês' : dayMonth(o.next!.date)}', '− ${m(o.committed)}'),
              const Divider(height: 18),
              KeyValueRow(o.available < 0 ? 'Falta' : 'Disponível', m(o.available.abs()), strong: true, color: o.available < 0 ? q.dangerInk : q.okInk),
            ]),
          ),
          QCard(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const QIcon('calendario', size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  o.next == null
                      ? 'Sem recebimento previsto. O cálculo vai até o fim do mês. Renda variável entra quando você registrar o que recebeu.'
                      : 'Próximo recebimento previsto: ${o.next!.label}, ${dayMonth(o.next!.date)}, ${m(o.next!.amount)}. Renda prevista não entra no disponível: ela só marca até quando o dinheiro de hoje precisa durar.',
                  style: context.t.bodyMedium,
                ),
              ),
            ]),
          ),
          if (o.commitments.isNotEmpty) ...[
            const SectionTitle('O que já está comprometido'),
            QCard(padding: EdgeInsets.zero, child: Column(children: [for (final c in o.commitments) commitment(c)])),
          ],
          if (o.everydayUnknown)
            QCard(
              borderColor: QColors.gold.withValues(alpha: .5),
              onTap: () => shell.push(const CategoriesPage()),
              child: Text('Os gastos do dia a dia (mercado, transporte) ainda não entram no cálculo: não há limites nem meses anteriores registrados. Defina limites por categoria para o disponível ficar mais realista.', style: context.t.bodyMedium),
            ),
          const SectionTitle('E se eu gastar?'),
          QCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: _spend,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor da compra', prefixText: r'R$ '),
                onChanged: (_) => setState(() {}),
              ),
              if (check != null) ...[
                const SizedBox(height: 10),
                if (check.fits)
                  Text(hide ? 'Cabe no disponível.' : 'Cabe. Depois dela sobram ${brl(check.left)} até ${untilLabel(o)}.', style: context.t.bodyMedium?.copyWith(color: q.okInk, fontWeight: FontWeight.w700))
                else ...[
                  Text(hide ? 'Passa do disponível.' : 'Passa ${brl(-check.left)} do disponível. Esse dinheiro sairia de:', style: context.t.bodyMedium?.copyWith(color: q.dangerInk, fontWeight: FontWeight.w700)),
                  for (final (label, v) in check.takenFrom) KeyValueRow(label, m(v)),
                  const SizedBox(height: 4),
                  Text('Dá para esperar o recebimento, dividir sem juros só se a parcela couber nos próximos meses, ou escolher o que adiar.', style: context.t.bodySmall),
                ],
              ],
            ]),
          ),
        ],
        SectionTitle('Contas', trailing: TextButton(onPressed: () => showAccountSheet(context, null), child: const Text('Adicionar'))),
        if (st.accounts.isNotEmpty)
          QCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final a in st.accounts)
                ActionRow(
                  icon: a.kind == AccountKind.cash ? 'carteira' : a.kind == AccountKind.savings ? 'guardar' : 'cartao',
                  title: a.name,
                  subtitle: '${a.counts ? '' : 'fora do disponível · '}informado em ${informedAt(a.updatedAt)}',
                  trailing: Text(m(a.balance), style: context.t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                  onTap: () => showAccountSheet(context, a),
                ),
            ]),
          ),
        Row(children: [
          Expanded(child: SecondaryButton('Conta a pagar', icon: 'adicionar', onPressed: () => showRecurringSheet(context, null, initial: Freq.once))),
          const SizedBox(width: 10),
          Expanded(child: SecondaryButton('Recorrentes', icon: 'calendario', onPressed: () => shell.push(const RecurringPage()))),
        ]),
        Text('O Quita não move dinheiro nem acessa o seu banco. Os saldos são os que você informa; com Open Finance (quando disponível), poderão vir do banco com a sua autorização.', style: context.t.bodySmall),
      ],
    );
  }
}

/// Informar ou atualizar uma conta.
Future<void> showAccountSheet(BuildContext context, CashAccount? a) async {
  final st = AppScope.read(context);
  final name = TextEditingController(text: a?.name ?? 'Conta corrente');
  final bal = TextEditingController(text: a == null ? '' : centsToInput(a.balance));
  var kind = a?.kind ?? AccountKind.checking;
  var counts = a?.counts ?? true;
  final form = GlobalKey<FormState>();
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: ListView(shrinkWrap: true, children: [
            Text(a == null ? 'Nova conta' : 'Atualizar ${a.name}', style: ctx.t.titleLarge),
            const SizedBox(height: 12),
            TextFormField(
              controller: name,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Nubank, Caixa, Carteira'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Dê um nome.' : null,
            ),
            DropdownButtonFormField<AccountKind>(
              isExpanded: true,
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [for (final k in AccountKind.values) DropdownMenuItem(value: k, child: Text(accountKindLabel(k)))],
              onChanged: (v) => set(() {
                kind = v ?? kind;
                if (a == null) counts = kind != AccountKind.savings;
              }),
            ),
            const SizedBox(height: 12),
            FormMoneyField(controller: bal, label: 'Saldo hoje', helper: 'O valor que o app do banco mostra agora.'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: counts,
              title: const Text('Entra no disponível para gastar'),
              subtitle: const Text('Desligue para a conta da reserva ou um dinheiro que não deve ser gasto.'),
              onChanged: (v) => set(() => counts = v),
            ),
            const SizedBox(height: 12),
            PrimaryButton('Salvar', onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
            }),
            if (a != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text('Tirar esta conta', style: TextStyle(color: ctx.q.dangerInk))),
          ]),
        ),
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  if (action == 'delete') {
    await st.deleteAccount(a!);
    if (context.mounted) toast(context, '${a.name} saiu do cálculo. O dinheiro continua no banco.');
    return;
  }
  final v = parseCents(bal.text)!;
  if (a == null) {
    await st.addAccount(name: name.text, kind: kind, balance: v, counts: counts);
  } else {
    await st.updateAccount(a, name: name.text, kind: kind, balance: v, counts: counts);
  }
  if (context.mounted) toast(context, 'Saldo salvo. O disponível foi recalculado.');
}
