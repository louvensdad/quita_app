import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/calendar.dart';
import '../../domain/model.dart';
import '../../domain/reminders.dart';
import '../../shared/widgets.dart';
import '../debts/debt_detail_page.dart';

const _weekdays = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

Color calColor(CalKind k) => switch (k) {
      CalKind.income => QColors.primary,
      CalKind.due => QColors.warning,
      CalKind.paid => QColors.info,
    };

String calLabel(CalKind k) => switch (k) {
      CalKind.income => 'Recebimento',
      CalKind.due => 'Vencimento',
      CalKind.paid => 'Pago',
    };

/// Calendário mensal: recebimento, vencimentos e pagamentos registrados; lista do dia; próximos vencimentos; peso por semana.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  int _offset = 0;
  int? _day;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final hide = st.privacy;
    final now = st.now;
    final base = DateTime(now.year, now.month + _offset, 1);
    final cal = monthCalendar(st.debts, st.budget, st.history, base.year, base.month);
    final isCur = _offset == 0;
    final sel = (_day ?? (isCur ? now.day : 1)).clamp(1, cal.daysInMonth);
    final items = cal.on(sel);
    final upcoming = st.openDebts.where((d) => d.dueDay != null).map((d) => (d: d, nd: nextDue(d.dueDay!, now))).toList()..sort((a, b) {
        // Atrasadas primeiro: o vencimento deste mês já passou, mesmo que o próximo esteja longe.
        final la = st.statusOf(a.d) == DebtStatus.late ? 0 : 1, lb = st.statusOf(b.d) == DebtStatus.late ? 0 : 1;
        return la != lb ? la - lb : a.nd.days.compareTo(b.nd.days);
      });
    final noDay = st.openDebts.where((d) => d.dueDay == null).length;
    final maxWeek = cal.weeks.fold(0, math.max);
    String v(int c) => hide ? r'R$ ••••' : brl(c);

    void move(int delta) => setState(() {
          _offset += delta;
          _day = null;
        });

    return QPage(header: const SubHeader('Calendário', subtitle: 'Seus vencimentos organizados para você não se perder.'), children: [
      Row(children: [
        IconButton.outlined(style: IconButton.styleFrom(backgroundColor: q.surface, side: BorderSide(color: q.stroke)), onPressed: () => move(-1), tooltip: 'Mês anterior', icon: const QIcon('voltar', size: 20), constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: q.stroke)),
            child: Semantics(liveRegion: true, child: Text('${monthsFull[base.month - 1][0].toUpperCase()}${monthsFull[base.month - 1].substring(1)} de ${base.year}', style: context.t.titleSmall)),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(style: IconButton.styleFrom(backgroundColor: q.surface, side: BorderSide(color: q.stroke)), onPressed: () => move(1), tooltip: 'Próximo mês', icon: const QIcon('avancar', size: 20), constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
      ]),
      if (!isCur) Align(alignment: Alignment.center, child: TextButton(onPressed: () => setState(() { _offset = 0; _day = null; }), child: const Text('Voltar para este mês'))),
      QCard(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        child: Column(children: [
          Row(children: [for (final w in _weekdays) Expanded(child: ExcludeSemantics(child: Text(w, textAlign: TextAlign.center, style: context.t.labelMedium?.copyWith(fontWeight: FontWeight.w700))))]),
          const SizedBox(height: 6),
          for (var row = 0; row * 7 < cal.firstWeekday + cal.daysInMonth; row++)
            Row(children: [
              for (var col = 0; col < 7; col++)
                Expanded(child: _cell(context, cal, row * 7 + col - cal.firstWeekday + 1, isCur ? now.day : null, sel)),
            ]),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 4, children: [
            for (final k in CalKind.values)
              Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 9, height: 9, decoration: BoxDecoration(color: calColor(k), shape: BoxShape.circle)), const SizedBox(width: 5), Text(calLabel(k), style: context.t.bodySmall)]),
          ]),
        ]),
      ),
      SectionTitle('Dia $sel de ${monthsFull[base.month - 1]}'),
      if (items.isEmpty)
        Text('Nada marcado neste dia.', style: context.t.bodyMedium)
      else
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final it in items)
              ActionRow(
                icon: it.kind == CalKind.income ? 'carteira' : it.kind == CalKind.paid ? 'check' : 'calendario',
                iconColor: calColor(it.kind),
                title: it.name,
                subtitle: '${calLabel(it.kind)} · ${v(it.amount)}${it.kind == CalKind.income ? ' (referência, não é saldo)' : ''}',
                onTap: it.debtId != null && st.debtById(it.debtId!) != null ? () => shell.push(DebtDetailPage(debtId: it.debtId!)) : null,
              ),
          ]),
        ),
      const SectionTitle('Próximos vencimentos'),
      if (upcoming.isEmpty)
        Text(st.openDebts.isEmpty ? 'Nenhuma dívida em aberto.' : 'Nenhuma dívida tem dia de vencimento cadastrado.', style: context.t.bodyMedium)
      else
        QCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final u in upcoming.take(6))
              ActionRow(
                icon: st.statusOf(u.d) == DebtStatus.late ? 'alerta' : 'calendario',
                iconColor: st.statusOf(u.d) == DebtStatus.late ? q.dangerInk : null,
                title: u.d.name,
                subtitle: '${st.statusOf(u.d) == DebtStatus.late ? 'Atrasada · ' : ''}Vence ${brDate(isoDate(u.nd.date))} · ${u.nd.days == 0 ? 'hoje' : u.nd.days == 1 ? 'amanhã' : 'em ${u.nd.days} dias'}',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [MoneyText(math.min(u.d.minimum, u.d.balance), hidden: hide, style: context.t.titleSmall), const SizedBox(width: 4), QIcon('avancar', size: 18, color: q.muted)]),
                onTap: () => shell.push(DebtDetailPage(debtId: u.d.id)),
              ),
          ]),
        ),
      if (noDay > 0) Text(noDay == 1 ? 'Uma dívida está sem dia de vencimento e não aparece no calendário.' : '$noDay dívidas estão sem dia de vencimento e não aparecem no calendário.', style: context.t.bodySmall),
      if (maxWeek > 0) ...[
        const SectionTitle('Peso das parcelas por semana'),
        QCard(
          child: Column(children: [
            for (var i = 0; i < 5; i++)
              if (i < 4 || cal.daysInMonth > 28)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(width: 86, child: Text('Dias ${i * 7 + 1}–${i == 4 ? cal.daysInMonth : i * 7 + 7}', style: context.t.bodySmall)),
                    Expanded(child: QProgressBar(value: cal.weeks[i] / maxWeek, height: 10, color: i == cal.heaviest ? QColors.warning : null, label: 'Semana ${i + 1}')),
                    const SizedBox(width: 10),
                    SizedBox(width: 92, child: Text(v(cal.weeks[i]), textAlign: TextAlign.end, style: context.t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: q.text))),
                  ]),
                ),
            const SizedBox(height: 6),
            Text('A semana mais pesada é a dos dias ${cal.heaviest * 7 + 1} a ${cal.heaviest == 4 ? cal.daysInMonth : cal.heaviest * 7 + 7}. Se o recebimento vem depois, vale conversar com o credor sobre a data.', style: context.t.bodySmall),
          ]),
        ),
      ],
      const SectionTitle('Lembretes'),
      const ReminderSettingsCard(),
    ]);
  }

  Widget _cell(BuildContext context, MonthCalendar cal, int day, int? today, int sel) {
    if (day < 1 || day > cal.daysInMonth) return const SizedBox(height: 50);
    final q = context.q;
    final items = cal.on(day);
    final kinds = {for (final it in items) it.kind}.toList()..sort((a, b) => a.index.compareTo(b.index));
    final isSel = day == sel, isToday = day == today;
    final label = 'Dia $day${isToday ? ', hoje' : ''}${items.isEmpty ? '' : ': ${items.map((i) => '${calLabel(i.kind)} ${i.name}').join(', ')}'}';
    return Semantics(
      button: true,
      selected: isSel,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => _day = day),
        child: SizedBox(
          height: 50,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSel ? q.ctaBg : null,
                border: isToday && !isSel ? Border.all(color: q.accentInk, width: 1.5) : null,
              ),
              child: Text('$day', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 15, color: isSel ? q.ctaInk : q.text)),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final k in kinds) Container(width: 6, height: 6, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: calColor(k), shape: BoxShape.circle)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Lembretes locais de vencimento e exportação .ics. Valores ficam ocultos por padrão (a notificação aparece na tela bloqueada).
class ReminderSettingsCard extends StatefulWidget {
  const ReminderSettingsCard({super.key});
  @override
  State<ReminderSettingsCard> createState() => _ReminderSettingsCardState();
}

class _ReminderSettingsCardState extends State<ReminderSettingsCard> {
  bool _icsValues = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final r = st.reminders;
    final withDay = st.openDebts.where((d) => d.dueDay != null).length;
    final next = st.plannedReminders.firstOrNull;

    Future<void> set(ReminderSettings n) async {
      setState(() => _busy = true);
      final ok = await st.setReminders(n);
      if (!mounted) return;
      setState(() => _busy = false);
      if (!ok) toast(this.context, 'O celular não permitiu notificações. Libere nas configurações do sistema para usar os lembretes.');
    }

    return QCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
          value: r.enabled,
          onChanged: _busy ? null : (v) => set(r.copyWith(enabled: v)),
          title: Text('Avisar antes do vencimento', style: context.t.titleSmall),
          subtitle: Text(r.enabled ? (next == null ? 'Nenhum aviso pendente nos próximos meses.' : 'Próximo aviso: ${brDate(isoDate(next.when))} às ${next.when.hour}h.') : 'Notificação no celular, gerada neste aparelho.', style: context.t.bodySmall),
        ),
        if (r.enabled) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: QSegmented<int>(options: const [(0, 'No dia'), (1, '1 dia antes'), (3, '3 dias antes')], value: r.daysBefore, onChanged: (d) => set(r.copyWith(daysBefore: d))),
          ),
          SwitchListTile(
            value: r.showValues,
            onChanged: (v) => set(r.copyWith(showValues: v)),
            title: Text('Mostrar valores na notificação', style: context.t.titleSmall),
            subtitle: Text('Desligado, o aviso não mostra quanto você deve. Ele pode aparecer na tela bloqueada.', style: context.t.bodySmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Avisos às ${r.hour}h. Se o pagamento do mês já estiver registrado, o aviso do mês não aparece.', style: context.t.bodySmall),
          ),
        ],
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Levar para outro calendário', style: context.t.titleSmall),
        ),
        CheckboxListTile(
          value: _icsValues,
          onChanged: (v) => setState(() => _icsValues = v ?? false),
          title: Text('Incluir o valor das parcelas', style: context.t.bodyMedium?.copyWith(color: q.text)),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SecondaryButton('Exportar vencimentos (.ics)', icon: 'exportar', onPressed: withDay == 0
              ? null
              : () async {
                  try {
                    await st.shareIcs(values: _icsValues);
                  } catch (_) {
                    if (context.mounted) toast(context, 'Não foi possível abrir o compartilhamento.');
                  }
                }),
        ),
        if (withDay == 0) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Cadastre o dia de vencimento das dívidas para exportar.', style: context.t.bodySmall)),
      ]),
    );
  }
}
