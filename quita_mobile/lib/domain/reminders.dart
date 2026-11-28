/// Lembretes de vencimento e arquivo .ics. Domínio puro: decide o que agendar; quem agenda é a camada de dados.
library;

import 'dart:convert';
import 'dart:math' as math;

import '../core/money.dart';
import 'model.dart';

class ReminderSettings {
  final bool enabled;
  final int daysBefore; // 0 = no dia
  final int hour; // hora local do aviso
  final bool showValues; // valores na notificação (aparece na tela bloqueada)
  const ReminderSettings({this.enabled = false, this.daysBefore = 1, this.hour = 9, this.showValues = false});
  ReminderSettings copyWith({bool? enabled, int? daysBefore, int? hour, bool? showValues}) =>
      ReminderSettings(enabled: enabled ?? this.enabled, daysBefore: daysBefore ?? this.daysBefore, hour: hour ?? this.hour, showValues: showValues ?? this.showValues);
  Map<String, dynamic> toJson() => {'enabled': enabled, 'daysBefore': daysBefore, 'hour': hour, 'showValues': showValues};
  static ReminderSettings fromJson(Map<String, dynamic> j) => ReminderSettings(
      enabled: j['enabled'] as bool? ?? false, daysBefore: (j['daysBefore'] as int? ?? 1).clamp(0, 7), hour: (j['hour'] as int? ?? 9).clamp(0, 23), showValues: j['showValues'] as bool? ?? false);
}

class ReminderSpec {
  final int id;
  final DateTime when; // horário local (parede)
  final String title, body, payload;
  const ReminderSpec(this.id, this.when, this.title, this.body, this.payload);
  @override
  String toString() => '$id $when $title';
}

/// iOS aceita até 64 agendamentos por app; fica uma folga.
const maxReminders = 60;

/// Próximos avisos: [months] vencimentos por dívida em aberto, [daysBefore] dias antes, às [hour] horas.
/// Pula o vencimento deste mês se os pagamentos registrados no mês já cobrem a parcela, e horários já passados.
List<ReminderSpec> planReminders(List<Debt> debts, List<Movement> history, DateTime now, ReminderSettings s, {int months = 3}) {
  if (!s.enabled) return const [];
  final out = <ReminderSpec>[];
  for (final d in debts.where((d) => d.open && d.dueDay != null)) {
    for (var i = 0; i < months; i++) {
      final base = DateTime(now.year, now.month + i, 1);
      final due = dueInMonth(base.year, base.month, d.dueDay!);
      if (i == 0 && paidThisMonth(history, d.id, now) >= math.min(d.minimum, d.balance)) continue;
      final when = DateTime(due.year, due.month, due.day - s.daysBefore, s.hour);
      if (!when.isAfter(now)) continue;
      final quando = s.daysBefore == 0 ? 'vence hoje' : s.daysBefore == 1 ? 'vence amanhã' : 'vence em ${s.daysBefore} dias';
      final valor = s.showValues ? 'Parcela de ${brl(math.min(d.minimum, d.balance))} no dia ${due.day}.' : 'Parcela no dia ${due.day}.';
      out.add(ReminderSpec(d.id * 100 + i, when, '${d.name} $quando', '$valor Se já pagou, registre no Quita.', 'debt:${d.id}'));
    }
  }
  out.sort((a, b) => a.when.compareTo(b.when));
  return out.take(maxReminders).toList();
}

String _p2(int n) => n.toString().padLeft(2, '0');
String _ymd(DateTime d) => '${d.year}${_p2(d.month)}${_p2(d.day)}';
String _esc(String t) => t.replaceAll(r'\', r'\\').replaceAll(';', r'\;').replaceAll(',', r'\,').replaceAll(RegExp(r'\r?\n'), r'\n');

/// Dobra linhas em 75 bytes (RFC 5545), sem cortar caracteres UTF-8.
String _fold(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = <String>[];
  var cur = StringBuffer(), len = 0;
  for (final ch in line.runes.map(String.fromCharCode)) {
    final b = utf8.encode(ch).length;
    if (len + b > (out.isEmpty ? 75 : 74)) {
      out.add(cur.toString());
      cur = StringBuffer(ch);
      len = b;
    } else {
      cur.write(ch);
      len += b;
    }
  }
  out.add(cur.toString());
  return out.join('\r\n ');
}

/// Arquivo .ics com 12 vencimentos por dívida (porte do model.js da versão web). Valores só entram se a pessoa escolher.
String icsCalendar(List<Debt> debts, DateTime now, {bool values = false}) {
  final u = now.toUtc();
  final stamp = '${_ymd(u)}T${_p2(u.hour)}${_p2(u.minute)}${_p2(u.second)}Z';
  final lines = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Quita//Vencimentos//PT-BR', 'CALSCALE:GREGORIAN', 'X-WR-CALNAME:Quita · vencimentos'];
  final today = dayOf(now);
  for (final d in debts.where((d) => d.open && d.dueDay != null)) {
    for (var i = 0; i < 12; i++) {
      final base = DateTime(now.year, now.month + i, 1);
      final date = dueInMonth(base.year, base.month, d.dueDay!);
      if (date.isBefore(today)) continue;
      final next = DateTime(date.year, date.month, date.day + 1);
      lines.addAll([
        'BEGIN:VEVENT',
        'UID:quita-${d.id}-${base.year}${_p2(base.month)}@quita.local',
        'DTSTAMP:$stamp',
        'DTSTART;VALUE=DATE:${_ymd(date)}',
        'DTEND;VALUE=DATE:${_ymd(next)}',
        _fold('SUMMARY:${_esc('Quita: vence ${d.name}')}'),
        _fold('DESCRIPTION:${_esc(values ? 'Parcela planejada de ${brl(d.minimum)}. Confirme valores com o credor.' : 'Lembrete criado pelo Quita. Confirme valores com o credor.')}'),
        'BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:Vencimento amanhã', 'TRIGGER:-P1D', 'END:VALARM', 'END:VEVENT',
      ]);
    }
  }
  lines.add('END:VCALENDAR');
  return '${lines.join('\r\n')}\r\n';
}
