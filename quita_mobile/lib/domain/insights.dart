/// Avisos de prevenção calculados no aparelho a partir dos lançamentos, do saldo e do orçamento.
/// Nada é inventado: cada número vem dos registros da pessoa, e o texto diz de onde vem.
/// O objetivo é ajudar, não repreender.
library;

import 'dart:math' as math;

import '../core/money.dart';
import 'cash.dart';
import 'ledger.dart';
import 'model.dart';

/// Categorias que podem ser reduzidas sem tirar do essencial (base das sugestões de economia).
const flexibleCategories = {'lazer', 'compras', 'assinaturas', 'alimentacao'};

/// Agrupa valores em faixas, para a assinatura do aviso não mudar a cada centavo.
int bucket(int cents, int step) => cents ~/ step;

// ───────── preferências ─────────

class AlertPrefs {
  Set<AlertGroup> off;
  AlertLevel minLevel; // mostra deste nível para cima (danger é o mais alto)
  Map<String, String> dismissed; // id do aviso → assinatura dispensada
  bool pushImportant; // notificação no celular para avisos importantes (usa a permissão dos lembretes)
  Map<String, String> pushed; // id|assinatura → quando foi agendado (ISO)
  AlertPrefs({Set<AlertGroup>? off, this.minLevel = AlertLevel.info, Map<String, String>? dismissed, this.pushImportant = true, Map<String, String>? pushed})
      : off = off ?? {},
        dismissed = dismissed ?? {},
        pushed = pushed ?? {};

  Map<String, dynamic> toJson() => {'off': off.map((g) => g.name).toList(), 'minLevel': minLevel.name, 'dismissed': dismissed, 'pushImportant': pushImportant, 'pushed': pushed};
  static AlertPrefs fromJson(Map<String, dynamic> j) => AlertPrefs(
        off: ((j['off'] as List?) ?? const []).map((e) => AlertGroup.values.where((g) => g.name == e).firstOrNull).whereType<AlertGroup>().toSet(),
        minLevel: AlertLevel.values.where((l) => l.name == j['minLevel']).firstOrNull ?? AlertLevel.info,
        dismissed: ((j['dismissed'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        pushImportant: j['pushImportant'] as bool? ?? true,
        pushed: ((j['pushed'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      );

  bool shows(QuitaAlert a) => !off.contains(a.group) && a.level.index <= minLevel.index && dismissed[a.id] != a.signature;
}

// ───────── detecção ─────────

/// Cobrança que aparece em vários meses com valor parecido e ainda não é um recorrente cadastrado.
class RepeatedCharge {
  final String description;
  final int typical, months;
  const RepeatedCharge(this.description, this.typical, this.months);
}

/// Mesma descrição em pelo menos 3 dos últimos 4 meses (incluindo o atual), uma vez por mês, valor a até 5% da mediana
/// (assinatura tem preço fixo; mercado e restaurante variam), sem ligação com recorrente e sem recorrente ativo de mesmo nome.
List<RepeatedCharge> repeatedCharges(Ledger l, DateTime now) {
  final month = monthKey(now);
  final window = {for (var i = 0; i < 4; i++) addMonths(month, -i)};
  final known = l.recurring.where((r) => r.active).map((r) => normalizeDescription(r.description)).toSet();
  final byDesc = <String, Map<String, int>>{};
  final perMonth = <String, int>{};
  final shown = <String, String>{};
  for (final e in l.entries) {
    if (!e.active || e.kind != EntryKind.expense || e.recurringId != null || e.installments > 1 || !window.contains(e.month)) continue;
    final n = normalizeDescription(e.description);
    if (n.isEmpty || known.contains(n)) continue;
    shown[n] ??= e.description.trim();
    (byDesc[n] ??= {})[e.month] = ((byDesc[n] ?? {})[e.month] ?? 0) + e.amount;
    perMonth['$n|${e.month}'] = (perMonth['$n|${e.month}'] ?? 0) + 1;
  }
  final out = <RepeatedCharge>[];
  for (final MapEntry(key: n, value: months) in byDesc.entries) {
    if (months.length < 3 || months.keys.any((m) => perMonth['$n|$m']! > 1)) continue;
    final values = months.values.toList()..sort();
    final median = values[values.length ~/ 2];
    if (values.every((v) => (v - median).abs() <= median * 0.05)) out.add(RepeatedCharge(shown[n]!, median, months.length));
  }
  return out..sort((a, b) => b.typical.compareTo(a.typical));
}

/// Parcelas de compras já feitas que caem em cada um dos próximos [ahead] meses.
List<(String month, int amount)> futureInstallments(Ledger l, DateTime now, {int ahead = 6}) {
  final month = monthKey(now);
  return [
    for (var i = 1; i <= ahead; i++)
      (
        addMonths(month, i),
        l.entries.where((e) => e.active && e.installments > 1).fold(0, (a, e) => a + splitsInMonth(e, addMonths(month, i)).fold(0, (b, x) => b + x.amount)),
      ),
  ].where((x) => x.$2 > 0).toList();
}

/// Renda mensal esperada para comparar parcelas: a do orçamento; sem ela, a soma das receitas recorrentes mensais.
int expectedIncome(Ledger l, Budget b) {
  if (b.income > 0) return b.income;
  return l.recurring.where((r) => r.active && r.kind == EntryKind.income).fold(0, (a, r) => a + switch (r.freq) { Freq.monthly => r.amount, Freq.biweekly => r.amount * 2, Freq.weekly => r.amount * 4, Freq.once => 0 });
}

String _monthName(String m) => monthsFull[monthStart(m).month - 1];

/// Avisos sobre gastos e dinheiro. [priority]: para onde sugerir o que for economizado (dívida prioritária do plano, ou null).
List<QuitaAlert> spendingAlerts({required Ledger l, required List<Movement> history, required Budget budget, required CashOutlook cash, required DateTime now, String? priority}) {
  final out = <QuitaAlert>[];
  final month = monthKey(now);
  String name(String id) => l.category(id)?.name ?? 'Outros';

  // Importante: o dinheiro informado não cobre o que vence antes do próximo recebimento.
  if (cash.hasBalance && cash.available < 0) {
    final day = cash.next == null ? null : '${cash.next!.date.day.toString().padLeft(2, '0')}/${cash.next!.date.month.toString().padLeft(2, '0')}';
    final until = day ?? 'o fim do mês';
    final bills = cash.commitments.where((c) => c.kind == CommitKind.bill || c.kind == CommitKind.debt).fold(0, (a, c) => a + c.amount);
    out.add(QuitaAlert(
      'cash-short', AlertLevel.danger, day == null ? 'Pode faltar dinheiro antes do fim do mês' : 'Pode faltar dinheiro antes de $day',
      'Há ${brl(bills)} em contas e parcelas previstas até $until, e o saldo ${cash.estimated ? 'estimado' : 'informado'} é ${brl(cash.known)}. Faltam cerca de ${brl(-cash.available)} contando a reserva e o dia a dia. Veja o que dá para adiar ou negociar.',
      action: 'money', actionLabel: 'Ver o que pesa', group: AlertGroup.cash,
      signature: '${cash.until.toIso8601String().substring(0, 10)}|${bucket(-cash.available, 5000)}',
    ));
  }

  // Atenção: limites em risco ou estourados.
  final s = summarize(l, history, month);
  final limited = <String>{};
  for (final e in l.limits.entries) {
    final p = limitPace(e.key, e.value, s.spentBy[e.key] ?? 0, now, month);
    if (p.state == LimitState.ok) continue;
    limited.add(e.key);
    out.add(QuitaAlert(
      'limit-${e.key}', AlertLevel.warn, p.state == LimitState.over ? '${name(e.key)} passou do limite' : '${name(e.key)} perto do limite',
      '${limitMessage(p, name(e.key), brl)} Podemos reorganizar os próximos gastos para não faltar.',
      action: 'category:${e.key}', actionLabel: 'Ver os gastos', group: AlertGroup.limits,
      signature: '$month|${p.state.name}|${(p.used * 10).floor()}',
    ));
  }

  // Comportamento do mês: sem compras parceladas (a parcela já estava assumida; o aviso de parcelados cobre isso).
  final habits = Ledger(categories: l.categories, entries: l.entries.where((e) => e.installments <= 1).toList());

  // Informativo: categoria bem acima da média dos meses anteriores (sem repetir o que o limite já avisou).
  final rising = <CategoryTrend>[];
  for (final t in trends(habits, history, month)) {
    if (t.categoryId == debtCategoryId || limited.contains(t.categoryId) || t.monthsUsed < 2 || t.average < 5000) continue;
    if (t.current > t.average * 1.25 && t.delta >= 5000) rising.add(t);
  }
  for (final t in rising.take(2)) {
    out.add(QuitaAlert(
      'trend-${t.categoryId}', AlertLevel.info, 'Gastos com ${name(t.categoryId).toLowerCase()} acima do normal',
      '${brl(t.current)} neste mês, contra uma média de ${brl(t.average)} nos ${t.monthsUsed} meses anteriores. Quer ver onde dá para ajustar?',
      action: 'category:${t.categoryId}', actionLabel: 'Ver os gastos', group: AlertGroup.trends,
      signature: '$month|${bucket(t.delta, 5000)}',
    ));
  }

  // Informativo: cobranças que se repetem (assinaturas recorrentes e as que ainda não foram cadastradas).
  final repeated = repeatedCharges(l, now);
  final subs = l.recurring.where((r) => r.active && r.kind == EntryKind.expense && r.categoryId == 'assinaturas' && r.freq == Freq.monthly).toList();
  final count = repeated.length + subs.length;
  if (count >= 2) {
    final total = repeated.fold<int>(0, (a, r) => a + r.typical) + subs.fold<int>(0, (a, r) => a + r.amount);
    final names = [...subs.map((r) => r.description), ...repeated.map((r) => r.description)];
    out.add(QuitaAlert(
      'repeated', AlertLevel.info, '$count cobranças se repetem todo mês',
      '${names.take(4).join(', ')}${names.length > 4 ? ' e outras' : ''}: cerca de ${brl(total)} por mês. Vale revisar quais continuam necessárias.${repeated.isEmpty ? '' : ' As que não são recorrentes ainda podem ser cadastradas para entrar na previsão.'}',
      action: 'recurring', actionLabel: 'Revisar', group: AlertGroup.subscriptions,
      signature: (names.map(normalizeDescription).toList()..sort()).join('|'),
    ));
  }

  // Atenção ou informativo: parcelas já assumidas nos próximos meses.
  final future = futureInstallments(l, now);
  final income = expectedIncome(l, budget);
  if (future.isNotEmpty) {
    final peak = future.map((x) => x.$2).reduce(math.max);
    final share = income > 0 ? peak / income : null;
    if (share == null || share >= 0.05) {
      final last = future.last.$1;
      out.add(QuitaAlert(
        'installments', share != null && share >= 0.2 ? AlertLevel.warn : AlertLevel.info,
        'Parcelas já comprometem os próximos ${future.length} ${future.length == 1 ? 'mês' : 'meses'}',
        'Compras parceladas tomam até ${brl(peak)} por mês${share == null ? '' : ' (${(share * 100).round()}% da renda)'}, até ${_monthName(last)}. Veja o impacto antes de assumir outra.',
        action: 'entries', actionLabel: 'Ver as parcelas', group: AlertGroup.installments,
        signature: '${future.length}|${bucket(peak, 5000)}|$last',
      ));
    }
  }

  // Informativo: oportunidade realista — voltar à própria média nas categorias flexíveis.
  // Não aparece quando já falta dinheiro: aí o aviso importante vem primeiro.
  if (!(cash.hasBalance && cash.available < 0)) {
    final over = trends(habits, history, month).where((t) => flexibleCategories.contains(t.categoryId) && t.monthsUsed >= 2 && t.delta > 0).toList();
    final extra = over.fold(0, (a, t) => a + t.delta);
    final int amount = (math.min(extra, 30000) ~/ 1000) * 1000; // no máximo R$ 300, em dez reais redondos
    if (amount >= 5000) {
      final to = priority == null ? 'para a sua reserva' : 'para a sua reserva ou para adiantar $priority';
      out.add(QuitaAlert(
        'saving', AlertLevel.info, 'Dá para guardar ${brl(amount)} este mês',
        'Em ${over.map((t) => name(t.categoryId).toLowerCase()).take(3).join(', ')} você está acima da sua própria média. Voltando a ela, sobram cerca de ${brl(amount)} $to.',
        action: 'budget-tab', actionLabel: 'Ver o orçamento', group: AlertGroup.savings,
        signature: '$month|${bucket(amount, 5000)}',
      ));
    }
  }
  return out;
}
