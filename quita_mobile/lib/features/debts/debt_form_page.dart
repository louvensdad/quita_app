import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../core/money.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';

/// Cadastro e edição de dívida. Valida saldo não negativo e dia de 1 a 31. Mudar o saldo aqui registra um ajuste, não um pagamento.
class DebtFormPage extends StatefulWidget {
  const DebtFormPage({super.key, this.debt});
  final Debt? debt;
  @override
  State<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends State<DebtFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.debt?.name);
  late final _bal = TextEditingController(text: widget.debt == null ? '' : centsToInput(widget.debt!.balance));
  late final _min = TextEditingController(text: widget.debt == null ? '' : centsToInput(widget.debt!.minimum));
  late final _rate = TextEditingController(text: widget.debt?.rate == null ? '' : widget.debt!.rate.toString().replaceAll('.', ','));
  late final _day = TextEditingController(text: widget.debt?.dueDay?.toString() ?? '');
  late bool _unknown = widget.debt != null && widget.debt!.rate == null;
  late bool _essential = widget.debt?.essential ?? false;
  bool _busy = false;

  double? _parseRate(String v) {
    final r = double.tryParse(v.trim().replaceAll(',', '.'));
    return r == null || r < 0 || r > 100 ? null : r;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final st = AppScope.read(context);
    final rate = _unknown ? null : _parseRate(_rate.text);
    final day = int.tryParse(_day.text.trim());
    final bal = parseCents(_bal.text)!, min = parseCents(_min.text)!;
    final editing = widget.debt != null;
    if (editing) {
      await st.editDebt(widget.debt!, name: _name.text, balance: bal, rate: rate, minimum: min, dueDay: day, essential: _essential);
    } else {
      await st.addDebt(name: _name.text, balance: bal, rate: rate, minimum: min, dueDay: day, essential: _essential);
    }
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, editing ? 'Dívida atualizada.' : 'Dívida cadastrada. O plano já foi recalculado.');
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.debt != null;
    return QPage(
      waves: false,
      header: SubHeader(editing ? 'Editar dívida' : 'Nova dívida', subtitle: editing ? null : 'Uma de cada vez, sem pressa.'),
      children: [
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
              controller: _name,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome da dívida', hintText: 'Ex.: Cartão do banco'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Dê um nome para reconhecer a dívida.' : null,
            ),
            const SizedBox(height: 8),
            FormMoneyField(controller: _bal, label: 'Saldo atual', helper: editing ? 'Corrigir o saldo registra um ajuste. Ajuste não é pagamento.' : 'Valor que o credor cobra hoje (saldo informado, ainda sem confirmação).'),
            const SizedBox(height: 14),
            FormMoneyField(controller: _min, label: 'Parcela mensal', helper: 'Valor mínimo ou contratual por mês.'),
            const SizedBox(height: 14),
            TextFormField(
              controller: _rate,
              enabled: !_unknown,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Taxa de juros', suffixText: '% ao mês'),
              validator: (v) => _unknown ? null : (_parseRate(v ?? '') == null ? 'Use uma taxa de 0 a 100% ao mês, ou marque "Não sei a taxa".' : null),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _unknown,
              onChanged: (v) => setState(() => _unknown = v ?? false),
              title: const Text('Não sei a taxa'),
              subtitle: const Text('Taxa não informada não é zero. A previsão fica marcada como otimista até você completar.'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            TextFormField(
              controller: _day,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Dia do vencimento', helperText: 'Dias 29 a 31 valem o último dia dos meses menores.'),
              validator: (v) {
                final d = int.tryParse((v ?? '').trim());
                return d == null || d < 1 || d > 31 ? 'Use um dia de 1 a 31.' : null;
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _essential,
              onChanged: (v) => setState(() => _essential = v),
              title: const Text('Risco ao essencial'),
              subtitle: const Text('Moradia, luz, água ou comida. Por regra explícita sua, passa na frente de qualquer estratégia.'),
            ),
            const SizedBox(height: 16),
            PrimaryButton(editing ? 'Salvar alterações' : 'Cadastrar dívida', onPressed: _save, busy: _busy),
          ]),
        ),
      ],
    );
  }
}
