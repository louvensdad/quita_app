import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/decisions.dart';
import '../../domain/engine.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import '../debts/debt_form_page.dart';

/// Negociar melhor: compara proposta à vista e parcelada com a situação atual.
/// O app nunca aceita acordo pela pessoa: só calcula, prepara a mensagem e guarda o registro.
class NegotiatePage extends StatefulWidget {
  const NegotiatePage({super.key, this.debtId});
  final int? debtId;
  @override
  State<NegotiatePage> createState() => _NegotiatePageState();
}

class _NegotiatePageState extends State<NegotiatePage> {
  int? _id;
  final _cash = TextEditingController(), _entry = TextEditingController(), _parcel = TextEditingController(), _n = TextEditingController(text: '12');
  final _msg = TextEditingController();
  bool _msgEdited = false;
  final _checked = <int>{};

  @override
  void initState() {
    super.initState();
    _id = widget.debtId;
  }

  @override
  void dispose() {
    for (final c in [_cash, _entry, _parcel, _n, _msg]) {
      c.dispose();
    }
    super.dispose();
  }

  int _c(TextEditingController t) => parseCents(t.text) ?? 0;
  int get _installments => (int.tryParse(_n.text.trim()) ?? 1).clamp(1, 600);

  void _regen(Debt d) {
    if (_msgEdited) return;
    _msg.text = negotiationMessage(d.name, cash: _c(_cash), entry: _c(_entry), parcel: _c(_parcel), installments: _installments, money: brl);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    String v(int c) => hide ? r'R$ ••••' : brl(c);
    final open = st.openDebts;
    if (open.isEmpty) {
      return QPage(header: const SubHeader('Negociar melhor'), children: [
        EmptyState(icon: 'negociar', title: 'Nenhuma dívida em aberto', text: 'Cadastre uma dívida para comparar propostas de acordo.', action: 'Cadastrar dívida', onAction: () => shell.push(const DebtFormPage())),
      ]);
    }
    final d = open.where((x) => x.id == _id).firstOrNull ?? open.first;
    if (_id != d.id) {
      _id = d.id;
      _regen(d);
    }
    if (_msg.text.isEmpty) _regen(d);
    final cash = _c(_cash), entry = _c(_entry), parcel = _c(_parcel), n = _installments;
    final r = evaluateNegotiation(d, st.debts, st.budget, st.method, cash: cash, entry: entry, parcel: parcel, installments: n);
    String plan(AgreementOption o) => o.ok ? '${o.months} ${o.months == 1 ? 'mês' : 'meses'}' : 'sem previsão';
    final mine = st.proposals.where((p) => p.debtId == d.id).toList();

    return QPage(header: const SubHeader('Negociar melhor', subtitle: 'Compare antes de aceitar qualquer proposta.'), children: [
      if (st.demo) const StatusChip('Dados de exemplo', tone: ChipTone.warn, icon: 'alerta'),
      QCard(
        child: Row(children: [
          const IconTile('cartao', size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: d.id,
                itemHeight: 56,
                items: [
                  for (final x in open)
                    DropdownMenuItem(value: x.id, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.name, style: context.t.titleSmall), Text('Saldo: ${v(x.balance)}', style: context.t.bodySmall)])),
                ],
                onChanged: (id) => setState(() {
                  _id = id;
                  _msgEdited = false;
                  _regen(open.firstWhere((x) => x.id == id));
                }),
              ),
            ),
          ),
        ]),
      ),
      const SectionTitle('Proposta recebida'),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _money(_cash, 'À vista (com desconto)', d),
          const SizedBox(height: 12),
          _money(_entry, 'Entrada do parcelado (opcional)', d),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _n,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Parcelas', errorText: int.tryParse(_n.text.trim()) == null || int.parse(_n.text.trim()) < 1 || int.parse(_n.text.trim()) > 600 ? 'De 1 a 600' : null),
                onChanged: (_) => setState(() => _regen(d)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _money(_parcel, 'Valor da parcela', d)),
          ]),
          const SizedBox(height: 8),
          Text('Preencha o que o credor ofereceu: só à vista, só parcelado ou os dois.', style: context.t.bodySmall),
        ]),
      ),
      if (r == null)
        Text('Informe um valor à vista ou uma parcela para comparar com a situação atual.', style: context.t.bodyMedium)
      else ...[
        const SectionTitle('Comparar propostas'),
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            _Option(title: 'Sem acordo (situação atual)', value: v(r.comparison.base.cost), sub: 'Plano todo: ${plan(r.comparison.base)} · inclui as outras dívidas'),
            if (r.comparison.cash != null)
              _Option(title: 'À vista', value: v(cash), sub: '${r.discount != null && r.discount! > 0 ? '${pct(r.discount!, digits: 1)} de desconto sobre o saldo · ' : ''}plano todo: ${plan(r.comparison.cash!)}', best: r.cheaper == 'à vista'),
            if (r.comparison.installment != null)
              _Option(title: 'Parcelado (${n}x)', value: '${v(parcel)}/mês', sub: 'Total ${v(r.installmentTotal)}${entry > 0 ? ' com entrada' : ''} · plano todo: ${plan(r.comparison.installment!)}', best: r.cheaper == 'parcelado'),
          ]),
        ),
        if (r.cheaper != null) Text('Menor custo total: ${r.cheaper}. Os valores somam tudo o que você ainda vai pagar, inclusive nas outras dívidas.', style: context.t.bodyMedium),
        if (r.monthlyRate != null && r.monthlyRate! > 0) Text('O parcelado embute cerca de ${pct(r.monthlyRate!)} ao mês (${pct(r.annualRate!, digits: 1)} ao ano) em relação ao à vista.', style: context.t.bodyMedium),
        if (!r.parcelFits)
          QCard(
            color: q.dangerBg,
            borderColor: q.dangerInk.withValues(alpha: .4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              QIcon('alerta', color: q.dangerInk),
              const SizedBox(width: 10),
              Expanded(child: Text('A parcela de ${v(parcel)} não cabe no orçamento. Depois das outras parcelas, sobram ${v(r.room)} por mês para esta dívida. Acordo que não cabe tende a atrasar.', style: TextStyle(color: q.dangerInk, fontWeight: FontWeight.w600))),
            ]),
          ),
        if (cash > 0) Text('À vista exige o valor inteiro de uma vez. O Quita não sabe o saldo da sua conta: confira antes de aceitar.', style: context.t.bodySmall),
        SecondaryButton('Guardar proposta no histórico', icon: 'check', onPressed: () async {
          await st.addProposal(Proposal(id: 0, debtId: d.id, debtName: d.name, date: st.today, cash: cash, entry: entry, parcel: parcel, installments: parcel > 0 ? n : 0));
          if (context.mounted) toast(context, 'Proposta guardada. Nada foi aceito nem enviado.');
        }),
      ],
      const SectionTitle('Leve estas perguntas'),
      QCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (var i = 0; i < negotiationQuestions.length; i++)
            CheckboxListTile(
              value: _checked.contains(i),
              onChanged: (x) => setState(() => x == true ? _checked.add(i) : _checked.remove(i)),
              title: Text(negotiationQuestions[i].$1, style: context.t.titleSmall),
              subtitle: Text(negotiationQuestions[i].$2, style: context.t.bodySmall),
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ]),
      ),
      Text('As marcações servem para a conversa e não ficam salvas.', style: context.t.bodySmall),
      const SectionTitle('Mensagem para o credor'),
      TextField(
        controller: _msg,
        minLines: 5,
        maxLines: 12,
        onChanged: (_) => _msgEdited = true,
        decoration: const InputDecoration(labelText: 'Edite como preferir'),
      ),
      PrimaryButton('Copiar mensagem', icon: 'exportar', onPressed: () async {
        await Clipboard.setData(ClipboardData(text: _msg.text));
        if (context.mounted) toast(context, 'Mensagem copiada. Nada foi enviado.');
      }),
      if (_msgEdited)
        TextButton(
            onPressed: () => setState(() {
                  _msgEdited = false;
                  _regen(d);
                }),
            child: const Text('Refazer a mensagem com os valores')),
      Text('Envie só pelos canais oficiais do credor (app, site ou telefone do contrato). Desconfie de quem pede pagamento por link ou PIX para pessoa física.', style: context.t.bodySmall?.copyWith(color: q.warnInk)),
      if (mine.isNotEmpty) ...[
        SectionTitle('Propostas guardadas de ${d.name}'),
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final p in mine)
              ActionRow(
                icon: 'negociar',
                title: '${brDate(p.date)} · ${p.summary}',
                subtitle: [if (p.cash > 0) 'à vista ${v(p.cash)}', if (p.parcel > 0) '${p.entry > 0 ? 'entrada ${v(p.entry)} + ' : ''}${p.installments}x ${v(p.parcel)}'].join(' · '),
                onTap: () => setState(() {
                  _cash.text = p.cash > 0 ? centsToInput(p.cash) : '';
                  _entry.text = p.entry > 0 ? centsToInput(p.entry) : '';
                  _parcel.text = p.parcel > 0 ? centsToInput(p.parcel) : '';
                  _n.text = '${p.installments > 0 ? p.installments : 12}';
                  _msgEdited = false;
                  _regen(d);
                }),
                trailing: IconButton(
                  tooltip: 'Apagar proposta',
                  icon: Text('×', style: TextStyle(fontSize: 22, color: q.muted)),
                  onPressed: () async {
                    if (await confirmSheet(context, title: 'Apagar esta proposta?', text: 'Só o registro sai do histórico.', confirm: 'Apagar', danger: true)) await st.deleteProposal(p);
                  },
                ),
              ),
          ]),
        ),
      ],
    ]);
  }

  Widget _money(TextEditingController c, String label, Debt d) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, prefixText: r'R$ ', errorText: c.text.trim().isNotEmpty && parseCents(c.text) == null ? 'Valor inválido' : null),
        onChanged: (_) => setState(() => _regen(d)),
      );
}

class _Option extends StatelessWidget {
  const _Option({required this.title, required this.value, required this.sub, this.best = false});
  final String title, value, sub;
  final bool best;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: best ? q.accentInk : Colors.transparent, width: 4))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(title, style: context.t.titleSmall)),
              if (best) ...[const SizedBox(width: 8), const StatusChip('Menor custo', tone: ChipTone.ok)],
            ]),
            const SizedBox(height: 2),
            Text(sub, style: context.t.bodySmall),
          ]),
        ),
        const SizedBox(width: 8),
        Text(value, style: context.t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}
