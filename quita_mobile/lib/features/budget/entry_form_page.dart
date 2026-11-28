import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';

String monthTitle(String month) {
  final d = monthStart(month);
  final m = monthsFull[d.month - 1];
  return '${m[0].toUpperCase()}${m.substring(1)} de ${d.year}';
}

/// Ícone de um lançamento: categoria, ou o tipo quando não conta como gasto.
String entryIcon(Entry e, Ledger l) => switch (e.kind) {
      EntryKind.transfer => 'conexoes',
      EntryKind.cardPayment => 'cartao',
      _ => e.splits.length > 1 ? 'orcamento' : l.category(e.splits.firstOrNull?.categoryId ?? '')?.icon ?? 'mais',
    };

/// Registrar ou corrigir um lançamento. Também confirma um recorrente no mês.
/// Transferência própria e fatura não levam categoria: não contam como gasto.
class EntryFormPage extends StatefulWidget {
  const EntryFormPage({super.key, this.entry, this.confirm, this.on, this.kind = EntryKind.expense});
  final Entry? entry;
  final Recurring? confirm;
  /// Data prevista da ocorrência que está sendo confirmada.
  final DateTime? on;
  final EntryKind kind;
  @override
  State<EntryFormPage> createState() => _EntryFormPageState();
}

class _SplitRow {
  _SplitRow(this.categoryId, int cents) : amount = TextEditingController(text: cents == 0 ? '' : centsToInput(cents));
  String categoryId;
  final TextEditingController amount;
}

class _EntryFormPageState extends State<EntryFormPage> {
  final _form = GlobalKey<FormState>();
  late final Entry? _e = widget.entry;
  late final Recurring? _r = widget.confirm;
  late EntryKind _kind = _e?.kind ?? _r?.kind ?? widget.kind;
  late final _amount = TextEditingController(text: _e != null ? centsToInput(_e.amount) : _r != null ? centsToInput(_r.amount) : '');
  late final _desc = TextEditingController(text: _e?.description ?? _r?.description ?? '');
  late final _inst = TextEditingController(text: '${_e?.installments ?? 1}');
  late DateTime _date;
  late PayMethod _method = _e?.method ?? _r?.method ?? PayMethod.debit;
  String? _category;
  bool _userPicked = false, _split = false, _repeat = false, _busy = false;
  final List<_SplitRow> _rows = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    final today = st.now;
    if (_e != null) {
      _date = parseIso(_e.date);
      if (_e.splits.length > 1) {
        _split = true;
        _rows.addAll(_e.splits.map((s) => _SplitRow(s.categoryId, s.amount)));
      }
      _category = _e.splits.firstOrNull?.categoryId;
      _userPicked = true;
    } else if (_r != null) {
      final dim = DateTime(today.year, today.month + 1, 0).day;
      final d = widget.on ?? (_r.date != null ? parseIso(_r.date!) : DateTime(today.year, today.month, _r.day.clamp(1, dim)));
      _date = d.isAfter(today) ? DateTime(today.year, today.month, today.day) : d;
      _category = _r.categoryId;
      _userPicked = true;
    } else {
      _date = DateTime(today.year, today.month, today.day);
    }
  }

  bool get _counts => _kind == EntryKind.expense || _kind == EntryKind.income;
  bool get _income => _kind == EntryKind.income;

  List<Category> _cats(Ledger l) => _income ? l.incomeCategories : l.expenseCategories;

  void _onDescription(String v) {
    if (_userPicked || !_counts) return;
    final s = suggestCategory(AppScope.read(context).ledger, v, income: _income);
    if (s != null && s != _category) setState(() => _category = s);
  }

  int? get _installments => int.tryParse(_inst.text.trim());

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    final st = AppScope.read(context);
    final amount = parseCents(_amount.text)!;
    final splits = !_counts
        ? <Split>[]
        : _split
            ? [for (final r in _rows) Split(r.categoryId, parseCents(r.amount.text) ?? 0)]
            : [if (_category != null) Split(_category!, amount)];
    final n = _kind == EntryKind.expense && _method == PayMethod.credit ? (_installments ?? 1) : 1;
    setState(() => _busy = true);
    String? err;
    final date = isoDate(_date);
    if (_e != null) {
      err = await st.editEntry(_e, kind: _kind, amount: amount, date: date, description: _desc.text, method: _method, splits: splits, installments: n);
    } else {
      final (e, er) = await st.addEntry(kind: _kind, amount: amount, date: date, description: _desc.text, method: _method, splits: splits, installments: n, recurringId: _r?.id);
      err = er;
      if (e != null && _repeat && _r == null) await st.repeatMonthly(e);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context);
    toast(context, _e != null ? 'Lançamento corrigido.' : _r != null ? '${_r.description} confirmado em ${brDate(date)}.' : 'Lançamento registrado.');
  }

  Future<void> _remove() async {
    final st = AppScope.read(context);
    final e = _e!;
    await st.voidEntry(e);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: const Text('Lançamento removido.'), action: SnackBarAction(label: 'Desfazer', onPressed: () => st.restoreEntry(e)), duration: const Duration(seconds: 6)));
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final l = st.ledger;
    final q = context.q;
    final cats = _cats(l);
    if (_category != null && !cats.any((c) => c.id == _category)) _category = null;
    final amount = parseCents(_amount.text) ?? 0;
    final inst = _installments ?? 1;
    final splitSum = _rows.fold(0, (a, r) => a + (parseCents(r.amount.text) ?? 0));
    final suggested = !_userPicked && _category != null;
    return QPage(
      waves: false,
      header: SubHeader(_e != null ? 'Corrigir lançamento' : _r != null ? 'Confirmar ${_r.description}' : 'Novo lançamento',
          subtitle: _r != null ? 'Informe o valor e a data em que aconteceu de verdade.' : 'Registro do que você fez fora do app. Nada é pago por aqui.'),
      children: [
        Form(
          key: _form,
          onChanged: () => setState(() {}),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_r == null) ...[
              QSegmented<EntryKind>(
                options: [for (final k in EntryKind.values) (k, entryKindLabel(k))],
                value: _kind,
                onChanged: (k) => setState(() {
                  _kind = k;
                  if (!_userPicked) _category = null;
                  _split = false;
                  _onDescription(_desc.text);
                }),
              ),
              const SizedBox(height: 10),
            ],
            if (_kind == EntryKind.transfer)
              _Note('Dinheiro que só mudou de conta sua, por exemplo da corrente para a poupança. Não conta como gasto nem como receita.', q.muted),
            if (_kind == EntryKind.cardPayment)
              _Note('Pagar a fatura não é gasto novo: cada compra no cartão conta na data em que você a registra. Para não contar duas vezes, a fatura fica fora do total.', q.muted),
            const SizedBox(height: 6),
            FormMoneyField(controller: _amount, label: inst > 1 && _method == PayMethod.credit && _kind == EntryKind.expense ? 'Valor total da compra' : 'Valor', allowZero: false),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _onDescription,
              decoration: InputDecoration(labelText: 'Descrição', hintText: _income ? 'Ex.: Salário, Pix de cliente' : 'Ex.: Mercado, Uber, Farmácia'),
            ),
            const SizedBox(height: 4),
            DateField(label: _income ? 'Recebido em' : 'Data', value: _date, first: DateTime(2000), last: DateTime(st.now.year, st.now.month, st.now.day), onChanged: (d) => setState(() => _date = d)),
            const SizedBox(height: 14),
            if (_kind == EntryKind.expense) ...[
              DropdownButtonFormField<PayMethod>(
                isExpanded: true,
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Como pagou'),
                items: [for (final m in PayMethod.values) DropdownMenuItem(value: m, child: Text(payMethodLabel(m)))],
                onChanged: (m) => setState(() => _method = m ?? PayMethod.debit),
              ),
              const SizedBox(height: 12),
              if (_method == PayMethod.credit) ...[
                TextFormField(
                  controller: _inst,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Parcelas',
                    helperText: inst > 1 && amount > 0 ? '$inst parcelas de ${brl(installmentAmounts(amount, inst).last)}, uma por mês a partir de ${monthTitle(monthKey(_date)).toLowerCase()}.' : 'À vista: 1.',
                    helperMaxLines: 2,
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return n == null || n < 1 || n > 48 ? 'Use de 1 a 48.' : null;
                  },
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (_counts && !_split) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('cat-$_kind-$_category'),
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(labelText: 'Categoria', helperText: suggested ? 'Sugerida pelo que você já classificou. Troque se não for.' : null),
                items: [
                  for (final c in cats)
                    DropdownMenuItem(value: c.id, child: Row(children: [QIcon(c.icon, size: 20), const SizedBox(width: 10), Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis))])),
                ],
                validator: (v) => v == null ? 'Escolha uma categoria.' : null,
                onChanged: (v) => setState(() {
                  _category = v;
                  _userPicked = true;
                }),
              ),
              if (_category == debtCategoryId)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Note('Pagou a parcela de uma dívida cadastrada? Registre em Dívidas › Registrar pagamento: o saldo baixa e o valor já entra aqui. Use esta categoria para juros, tarifas e acordos fora do cadastro.', q.warnInk),
                ),
            ],
            if (_counts && _r == null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _split,
                title: const Text('Dividir entre categorias'),
                subtitle: const Text('Ex.: uma compra no mercado com comida e produtos de limpeza.'),
                onChanged: (v) => setState(() {
                  _split = v;
                  if (v && _rows.isEmpty) {
                    _rows.add(_SplitRow(_category ?? cats.first.id, amount));
                    _rows.add(_SplitRow(cats.firstWhere((c) => c.id != (_category ?? cats.first.id)).id, 0));
                  }
                }),
              ),
            if (_counts && _split) ...[
              for (final (i, r) in _rows.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 5,
                      child: DropdownButtonFormField<String>(
                        initialValue: cats.any((c) => c.id == r.categoryId) ? r.categoryId : cats.first.id,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: 'Parte ${i + 1}'),
                        items: [for (final c in cats) DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))],
                        onChanged: (v) => setState(() => r.categoryId = v ?? r.categoryId),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(flex: 4, child: FormMoneyField(controller: r.amount, label: 'Valor', allowZero: false)),
                    if (_rows.length > 2)
                      IconButton(tooltip: 'Tirar a parte ${i + 1}', onPressed: () => setState(() => _rows.removeAt(i)), icon: const Icon(Icons.close)),
                  ]),
                ),
              Row(children: [
                Expanded(
                  child: Text(splitSum == amount ? 'As partes somam o valor total.' : 'As partes somam ${brl(splitSum)}; faltam ${brl(amount - splitSum)}.',
                      style: context.t.bodySmall?.copyWith(color: splitSum == amount ? q.okInk : q.warnInk)),
                ),
                TextButton(onPressed: () => setState(() => _rows.add(_SplitRow(cats.first.id, 0))), child: const Text('Mais uma parte')),
              ]),
            ],
            if (_e == null && _r == null && _counts && !_split && !(_kind == EntryKind.expense && _method == PayMethod.credit && inst > 1))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _repeat,
                onChanged: (v) => setState(() => _repeat = v ?? false),
                title: Text(_income ? 'Recebo todo mês' : 'Acontece todo mês'),
                subtitle: Text('Vira um recorrente no dia ${_date.day}. Nos próximos meses aparece como previsto até você confirmar.'),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(fontFamily: 'PlusJakartaSans', color: q.dangerInk, fontWeight: FontWeight.w600))),
            const SizedBox(height: 16),
            PrimaryButton(_e != null ? 'Salvar correção' : _r != null ? 'Confirmar' : 'Registrar', onPressed: _save, busy: _busy),
            if (_e != null) ...[
              const SizedBox(height: 10),
              SecondaryButton('Remover lançamento', icon: 'alerta', onPressed: _remove),
            ],
          ]),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text, style: context.t.bodySmall?.copyWith(color: color));
}
