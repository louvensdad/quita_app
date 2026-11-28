import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/decisions.dart';
import '../../domain/engine.dart';
import '../../domain/model.dart';
import '../../domain/planning.dart';
import '../../shared/chart.dart';
import '../../shared/widgets.dart';
import '../debts/debt_form_page.dart';

/// Simulador de vida: bico, pagamento extra, imprevisto e queda de renda contra o plano atual.
/// Nada aqui altera pagamentos ou saldos. Aplicar muda só o valor mensal e a estratégia, depois de confirmar.
class SimulatePage extends StatefulWidget {
  const SimulatePage({super.key});
  @override
  State<SimulatePage> createState() => _SimulatePageState();
}

class _SimulatePageState extends State<SimulatePage> {
  Scenario? _sc;
  final _monthly = TextEditingController(), _extra = TextEditingController();

  void _reset(Scenario s) {
    _sc = s.copy();
    _monthly.text = centsToInput(s.monthly);
    _extra.text = s.extra > 0 ? centsToInput(s.extra) : '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sc == null) _reset(AppScope.read(context).currentScenario);
  }

  @override
  void dispose() {
    _monthly.dispose();
    _extra.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    final sc = _sc!;
    String v(int c) => hide ? r'R$ ••••' : brl(c);

    if (st.openDebts.isEmpty) {
      return QPage(header: const SubHeader('Simular'), children: [
        EmptyState(icon: 'simular', title: 'Nada para simular ainda', text: 'Cadastre uma dívida para ver como bicos, imprevistos ou pagamentos extras mudam o prazo.', action: 'Cadastrar dívida', onAction: () => shell.push(const DebtFormPage())),
      ]);
    }

    final debts = st.engineDebts;
    final cur = st.currentScenario.run(debts);
    final sim = sc.run(debts);
    final monthsDiff = cur.ok && sim.ok ? cur.months - sim.months : null;
    final interestDiff = cur.interest - sim.interest;
    final margin = st.budget.available - sc.monthly;
    String months(SimResult r) => r.ok ? (r.months == 0 ? 'Agora' : '${r.months} ${r.months == 1 ? 'mês' : 'meses'}') : 'Sem previsão';
    final changed = sc.monthly != st.budget.plan || sc.method != st.method;

    return QPage(header: const SubHeader('Simulador de vida', subtitle: 'E se algo mudar? Teste sem mexer nos seus registros.'), children: [
      if (st.demo) const StatusChip('Dados de exemplo', tone: ChipTone.warn, icon: 'alerta'),
      const SectionTitle('Atalhos'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in LabPreset.values)
          ActionChip(
            avatar: QIcon(p == LabPreset.gig || p == LabPreset.extraPayment ? 'adicionar' : 'alerta', size: 18, color: p == LabPreset.gig || p == LabPreset.extraPayment ? q.okInk : q.warnInk),
            label: Text(presetLabel(p)),
            onPressed: () => setState(() {
              applyPreset(sc, p);
              if (p == LabPreset.extraPayment) _extra.text = centsToInput(sc.extra);
            }),
          ),
      ]),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextField(
                controller: _monthly,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Pagamento mensal', prefixText: r'R$ ', errorText: parseCents(_monthly.text) == null ? 'Valor inválido' : null),
                onChanged: (t) => setState(() => sc.monthly = parseCents(t) ?? sc.monthly),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _extra,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Extra único', helperText: 'Pago neste mês', prefixText: r'R$ ', errorText: _extra.text.isNotEmpty && parseCents(_extra.text) == null ? 'Valor inválido' : null),
                onChanged: (t) => setState(() => sc.extra = t.trim().isEmpty ? 0 : parseCents(t) ?? sc.extra),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          QSegmented<Method>(options: [for (final m in Method.values) (m, methodLabel(m))], value: sc.method, onChanged: (m) => setState(() => sc.method = m)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('Eventos', style: context.t.titleSmall)),
            TextButton(onPressed: () => _editEvent(context, null), child: const Text('Adicionar evento')),
          ]),
          if (sc.events.isEmpty)
            Text('Nenhum evento. Use os atalhos ou adicione entradas e saídas por mês.', style: context.t.bodySmall)
          else
            for (var i = 0; i < sc.events.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  color: q.raised,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _editEvent(context, i),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      child: Row(children: [
                        QIcon(sc.events[i].inflow ? 'adicionar' : 'alerta', size: 20, color: sc.events[i].inflow ? q.okInk : q.warnInk),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${sc.events[i].inflow ? '+' : '−'} ${v(sc.events[i].amount)} por mês', style: context.t.titleSmall),
                            Text(_eventWhen(sc.events[i], st.now), style: context.t.bodySmall),
                          ]),
                        ),
                        IconButton(tooltip: 'Remover evento', onPressed: () => setState(() => sc.events.removeAt(i)), icon: Text('×', style: TextStyle(fontSize: 22, color: q.muted))),
                      ]),
                    ),
                  ),
                ),
              ),
        ]),
      ),
      const SectionTitle('Seu novo cenário'),
      Row(children: [
        Expanded(child: _Stat(label: 'Prazo estimado', value: months(sim), note: monthsDiff == null ? (sim.ok ? null : 'O valor não cobre os juros') : monthsDiff == 0 ? 'Igual ao atual' : monthsDiff > 0 ? '$monthsDiff ${monthsDiff == 1 ? 'mês' : 'meses'} a menos' : '${-monthsDiff} ${monthsDiff == -1 ? 'mês' : 'meses'} a mais', good: (monthsDiff ?? 0) > 0, bad: (monthsDiff ?? 0) < 0 || !sim.ok)),
        const SizedBox(width: 10),
        Expanded(child: _Stat(label: interestDiff >= 0 ? 'Economia de juros' : 'Juros a mais', value: v(interestDiff.abs()), note: 'Total: ${v(sim.interest)}', good: interestDiff > 0, bad: interestDiff < 0)),
      ]),
      _Stat(label: 'Margem por mês depois do plano', value: v(margin), note: margin < 0 ? 'O pagamento passa do disponível no orçamento.' : 'Disponível de ${v(st.budget.available)} menos o pagamento mensal.', bad: margin < 0, wide: true),
      if (sim.ok && sim.months > 0) Text('Termina em ${endLabel(sim.months, st.now)}${cur.ok ? '; o plano atual termina em ${endLabel(cur.months, st.now)}' : ''}.', style: context.t.bodyMedium),
      QCard(
        child: FinancialChart(
          title: 'Saldo das dívidas',
          now: st.now,
          hidden: hide,
          series: [
            ChartSeries('Plano atual (${months(cur)})', cur.points, QColors.info, dashed: true),
            ChartSeries('Simulado (${months(sim)})', sim.points, QColors.accent),
          ],
        ),
      ),
      PrimaryButton('Guardar cenário', icon: 'check', onPressed: () => _save(context)),
      SecondaryButton('Aplicar valor mensal e estratégia', onPressed: changed && parseCents(_monthly.text) != null ? () => _apply(context) : null),
      Text('Aplicar muda só o valor mensal do plano e a estratégia. Extra e eventos continuam hipotéticos e nunca viram pagamento registrado.', style: context.t.bodySmall),
      TextButton(onPressed: () => setState(() => _reset(st.currentScenario)), child: const Text('Recomeçar do plano atual')),
      if (st.scenarios.isNotEmpty) ...[
        const SectionTitle('Cenários guardados'),
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final s in st.scenarios)
              ActionRow(
                icon: 'simular',
                title: s.name,
                subtitle: '${v(s.monthly)}/mês · ${methodLabel(s.method).toLowerCase()}${s.extra > 0 ? ' · extra ${v(s.extra)}' : ''}${s.events.isNotEmpty ? ' · ${s.events.length} ${s.events.length == 1 ? 'evento' : 'eventos'}' : ''}',
                onTap: () {
                  setState(() => _reset(s));
                  toast(context, 'Cenário carregado.');
                },
                trailing: IconButton(
                  tooltip: 'Apagar cenário',
                  icon: Text('×', style: TextStyle(fontSize: 22, color: q.muted)),
                  onPressed: () async {
                    if (await confirmSheet(context, title: 'Apagar "${s.name}"?', text: 'Só o cenário salvo sai. Seu plano não muda.', confirm: 'Apagar', danger: true)) await st.deleteScenario(s);
                  },
                ),
              ),
          ]),
        ),
      ],
    ]);
  }

  String _eventWhen(LabEvent e, DateTime now) {
    final start = monthLabel(DateTime(now.year, now.month + e.from - 1, 1));
    if (e.len <= 1) return 'Só em $start';
    if (e.len >= 600) return 'A partir de $start';
    return '$start a ${monthLabel(DateTime(now.year, now.month + e.from + e.len - 2, 1))} (${e.len} meses)';
  }

  Future<void> _editEvent(BuildContext context, int? index) async {
    final sc = _sc!;
    final old = index == null ? null : sc.events[index];
    var inflow = old?.inflow ?? true;
    final amount = TextEditingController(text: old == null ? '' : centsToInput(old.amount));
    final from = TextEditingController(text: '${old?.from ?? 1}');
    final len = TextEditingController(text: '${old?.len ?? 1}');
    final form = GlobalKey<FormState>();
    String? intRange(String? s, int min, int max) {
      final n = int.tryParse((s ?? '').trim());
      return n == null || n < min || n > max ? 'Use de $min a $max.' : null;
    }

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
              Text(old == null ? 'Novo evento' : 'Editar evento', style: ctx.t.titleLarge),
              const SizedBox(height: 12),
              QSegmented<bool>(options: const [(true, 'Entrada (bico, extra)'), (false, 'Saída (imprevisto)')], value: inflow, onChanged: (x) => set(() => inflow = x)),
              const SizedBox(height: 12),
              FormMoneyField(controller: amount, label: 'Valor por mês', allowZero: false),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: TextFormField(controller: from, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Começa no mês', helperText: '1 = este mês'), validator: (s) => intRange(s, 1, 600))),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(controller: len, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dura (meses)'), validator: (s) => intRange(s, 1, 600))),
              ]),
              const SizedBox(height: 16),
              PrimaryButton(old == null ? 'Adicionar' : 'Salvar', icon: 'check', onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              }),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final e = LabEvent(inflow: inflow, amount: parseCents(amount.text)!, from: int.parse(from.text.trim()), len: int.parse(len.text.trim()));
    setState(() => index == null ? sc.events.add(e) : sc.events[index] = e);
  }

  Future<void> _save(BuildContext context) async {
    final st = AppScope.read(context);
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Guardar cenário'),
        content: TextField(controller: name, autofocus: true, maxLength: 50, decoration: InputDecoration(labelText: 'Nome', hintText: 'Cenário de ${brDate(st.today)}')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar'))],
      ),
    );
    if (ok != true || !context.mounted) return;
    final err = await st.saveScenario(_sc!, name.text);
    if (context.mounted) toast(context, err ?? 'Cenário guardado neste aparelho.');
  }

  Future<void> _apply(BuildContext context) async {
    final st = AppScope.read(context);
    final sc = _sc!;
    final ok = await confirmSheet(
      context,
      title: 'Aplicar ao seu plano?',
      text: 'O valor mensal do plano passa para ${brl(sc.monthly)} e a estratégia para ${methodLabel(sc.method).toLowerCase()}. Extra e eventos não são registrados. Pagamentos e saldos não mudam.',
      confirm: 'Aplicar',
    );
    if (!ok || !context.mounted) return;
    await st.applyScenario(sc);
    if (context.mounted) toast(context, 'Valor mensal e estratégia aplicados.');
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.note, this.good = false, this.bad = false, this.wide = false});
  final String label, value;
  final String? note;
  final bool good, bad, wide;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final c = bad ? q.dangerInk : good ? q.okInk : q.text;
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: context.t.bodySmall),
        const SizedBox(height: 4),
        Text(value, style: context.t.titleLarge?.copyWith(fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
        if (note != null) ...[const SizedBox(height: 2), Text(note!, style: context.t.bodySmall?.copyWith(color: c, fontWeight: FontWeight.w600))],
      ]),
    );
  }
}
