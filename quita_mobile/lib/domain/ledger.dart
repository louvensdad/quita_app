/// Lançamentos do mês: receitas, gastos, transferências entre contas próprias e pagamentos de fatura.
/// Domínio puro, centavos inteiros. Nada aqui move dinheiro: são registros do que a pessoa fez fora do app.
///
/// Regras de contagem (para não contar duas vezes):
/// - Transferência entre contas próprias não é gasto nem receita.
/// - Pagamento de fatura não é gasto: as compras no cartão já contam na data da compra.
/// - Compra parcelada conta cada parcela no mês dela.
/// - Pagamento de dívida é registrado em Dívidas (Movement) e entra no resumo como categoria "Dívidas", lido de lá.
library;

import 'dart:math' as math;

import 'cash.dart';
import 'insights.dart';
import 'model.dart';

enum EntryKind { expense, income, transfer, cardPayment }

enum PayMethod { debit, credit, pix, cash, boleto, other }

String entryKindLabel(EntryKind k) => switch (k) {
      EntryKind.expense => 'Gasto',
      EntryKind.income => 'Receita',
      EntryKind.transfer => 'Entre contas',
      EntryKind.cardPayment => 'Fatura',
    };

String payMethodLabel(PayMethod m) => switch (m) {
      PayMethod.debit => 'Débito',
      PayMethod.credit => 'Crédito',
      PayMethod.pix => 'Pix',
      PayMethod.cash => 'Dinheiro',
      PayMethod.boleto => 'Boleto',
      PayMethod.other => 'Outro',
    };

/// Categoria de gasto ou de receita. As padrão não podem ser excluídas.
class Category {
  final String id;
  String name, icon;
  final bool income, builtIn;
  Category({required this.id, required this.name, required this.icon, this.income = false, this.builtIn = false});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'icon': icon, 'income': income, 'builtIn': builtIn};
  static Category fromJson(Map<String, dynamic> j) =>
      Category(id: j['id'] as String, name: j['name'] as String, icon: j['icon'] as String? ?? 'mais', income: j['income'] as bool? ?? false, builtIn: j['builtIn'] as bool? ?? false);
}

/// Categoria em que entram os pagamentos registrados em Dívidas.
const debtCategoryId = 'dividas';
const otherCategoryId = 'outros';
const otherIncomeId = 'outras-receitas';

List<Category> defaultCategories() => [
      Category(id: 'moradia', name: 'Moradia', icon: 'moradia', builtIn: true),
      Category(id: 'alimentacao', name: 'Alimentação', icon: 'carteira', builtIn: true),
      Category(id: 'transporte', name: 'Transporte', icon: 'carro', builtIn: true),
      Category(id: 'saude', name: 'Saúde', icon: 'escudo', builtIn: true),
      Category(id: 'educacao', name: 'Educação', icon: 'curso', builtIn: true),
      Category(id: 'lazer', name: 'Lazer', icon: 'viagem', builtIn: true),
      Category(id: 'compras', name: 'Compras', icon: 'cartao', builtIn: true),
      Category(id: 'assinaturas', name: 'Assinaturas', icon: 'calendario', builtIn: true),
      Category(id: debtCategoryId, name: 'Dívidas', icon: 'dividas', builtIn: true),
      Category(id: 'familia', name: 'Família', icon: 'perfil', builtIn: true),
      Category(id: otherCategoryId, name: 'Outros', icon: 'mais', builtIn: true),
      Category(id: 'salario', name: 'Salário', icon: 'carteira', income: true, builtIn: true),
      Category(id: 'renda-extra', name: 'Renda extra', icon: 'energia', income: true, builtIn: true),
      Category(id: otherIncomeId, name: 'Outras receitas', icon: 'mais', income: true, builtIn: true),
    ];

/// Parte de um lançamento numa categoria. A soma das partes é o valor do lançamento.
class Split {
  final String categoryId;
  final int amount;
  const Split(this.categoryId, this.amount);
  Map<String, dynamic> toJson() => {'c': categoryId, 'a': amount};
  static Split fromJson(Map<String, dynamic> j) => Split(j['c'] as String, j['a'] as int);
}

class Entry {
  final int id;
  EntryKind kind;
  int amount; // total, positivo
  String date, description; // data civil da compra ou do recebimento
  PayMethod method;
  List<Split> splits; // vazio em transferência e fatura
  int installments; // > 1 só em gasto no crédito
  int? recurringId;
  String? voidedAt; // removido pela pessoa (fica guardado para poder desfazer)
  final String createdAt;
  Entry({required this.id, required this.kind, required this.amount, required this.date, required this.description, this.method = PayMethod.debit, this.splits = const [], this.installments = 1, this.recurringId, this.voidedAt, required this.createdAt});

  bool get active => voidedAt == null;
  bool get counts => kind == EntryKind.expense || kind == EntryKind.income;
  String get month => date.substring(0, 7);

  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind.name, 'amount': amount, 'date': date, 'description': description, 'method': method.name,
        'splits': splits.map((s) => s.toJson()).toList(), 'installments': installments, 'recurringId': recurringId, 'voidedAt': voidedAt, 'createdAt': createdAt,
      };
  static Entry fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as int, kind: EntryKind.values.byName(j['kind'] as String), amount: j['amount'] as int, date: j['date'] as String, description: j['description'] as String? ?? '',
        method: PayMethod.values.byName(j['method'] as String? ?? 'debit'), splits: ((j['splits'] as List?) ?? const []).map((e) => Split.fromJson((e as Map).cast<String, dynamic>())).toList(),
        installments: j['installments'] as int? ?? 1, recurringId: j['recurringId'] as int?, voidedAt: j['voidedAt'] as String?, createdAt: j['createdAt'] as String,
      );
}

/// Mensal (dia do mês), quinzenal (dois dias do mês), semanal (dia da semana, 1 = segunda) ou uma vez (conta a pagar com data).
enum Freq { monthly, biweekly, weekly, once }

String freqLabel(Freq f) => switch (f) {
      Freq.monthly => 'Mensal',
      Freq.biweekly => 'Quinzenal',
      Freq.weekly => 'Semanal',
      Freq.once => 'Uma vez',
    };

const weekdays = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];

/// Gasto ou receita previsto. Não vira lançamento sozinho: a pessoa confirma quando acontece.
/// Enquanto não confirmado, é previsão (dinheiro projetado), nunca dinheiro real.
class Recurring {
  final int id;
  EntryKind kind; // expense ou income
  String description, categoryId;
  int amount, day; // day: dia do mês; no semanal, dia da semana (1 = segunda)
  int? day2; // quinzenal: o segundo dia do mês
  String? date; // uma vez: data da conta
  Freq freq;
  PayMethod method;
  bool active;
  Recurring({required this.id, required this.kind, required this.description, required this.categoryId, required this.amount, required this.day, this.method = PayMethod.debit, this.active = true, this.freq = Freq.monthly, this.day2, this.date});
  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind.name, 'description': description, 'categoryId': categoryId, 'amount': amount, 'day': day, 'method': method.name, 'active': active,
        'freq': freq.name, 'day2': day2, 'date': date,
      };
  static Recurring fromJson(Map<String, dynamic> j) => Recurring(
        id: j['id'] as int, kind: EntryKind.values.byName(j['kind'] as String), description: j['description'] as String, categoryId: j['categoryId'] as String,
        amount: j['amount'] as int, day: j['day'] as int, method: PayMethod.values.byName(j['method'] as String? ?? 'debit'), active: j['active'] as bool? ?? true,
        freq: Freq.values.byName(j['freq'] as String? ?? 'monthly'), day2: j['day2'] as int?, date: j['date'] as String?,
      );

  /// "Dia 10", "Dias 5 e 20", "Toda sexta", "Em 12/12/2026".
  String get when => switch (freq) {
        Freq.monthly => 'Dia $day',
        Freq.biweekly => 'Dias ${math.min(day, day2 ?? day)} e ${math.max(day, day2 ?? day)}',
        Freq.weekly => 'Toda ${weekdays[(day - 1).clamp(0, 6)]}',
        Freq.once => date == null ? 'Uma vez' : 'Em ${date!.substring(8, 10)}/${date!.substring(5, 7)}/${date!.substring(0, 4)}',
      };
}

/// Datas em que o recorrente acontece no mês, em ordem.
List<DateTime> occurrencesIn(Recurring r, String month) {
  final first = monthStart(month), dim = daysInMonthOf(month);
  DateTime at(int d) => DateTime(first.year, first.month, d.clamp(1, dim));
  switch (r.freq) {
    case Freq.monthly:
      return [at(r.day)];
    case Freq.biweekly:
      return ({at(r.day), at(r.day2 ?? r.day)}.toList()..sort());
    case Freq.weekly:
      return [for (var d = 1; d <= dim; d++) if (DateTime(first.year, first.month, d).weekday == r.day) DateTime(first.year, first.month, d)];
    case Freq.once:
      return r.date != null && r.date!.startsWith(month) ? [parseIso(r.date!)] : [];
  }
}

/// Uma ocorrência prevista e ainda não confirmada.
class Occurrence {
  final Recurring recurring;
  final DateTime date;
  const Occurrence(this.recurring, this.date);
}

/// Ocorrências do mês ainda sem lançamento. Confirmações contam por ordem: a primeira confirmação do mês cobre a
/// primeira data. "Uma vez" fica confirmado com qualquer lançamento ligado a ele.
List<Occurrence> pendingIn(Ledger l, String month) {
  final out = <Occurrence>[];
  for (final r in l.recurring) {
    if (!r.active) continue;
    final linked = l.entries.where((e) => e.active && e.recurringId == r.id);
    final occ = occurrencesIn(r, month);
    final done = r.freq == Freq.once ? (linked.isEmpty ? 0 : occ.length) : linked.where((e) => e.month == month).length;
    out.addAll(occ.skip(done).map((d) => Occurrence(r, d)));
  }
  return out..sort((a, b) => a.date.compareTo(b.date));
}

/// Tudo o que é lançamento, com sequência de ids própria (independente da renumeração da sincronização).
class Ledger {
  List<Category> categories;
  List<Entry> entries;
  List<Recurring> recurring;
  Map<String, int> limits; // categoria → limite mensal em centavos
  Map<String, String> memory; // descrição normalizada → categoria escolhida pela pessoa
  List<CashAccount> accounts; // saldos informados
  AlertPrefs alertPrefs; // quais avisos mostrar e quais foram dispensados
  int seq;
  Ledger({List<Category>? categories, List<Entry>? entries, List<Recurring>? recurring, Map<String, int>? limits, Map<String, String>? memory, List<CashAccount>? accounts, AlertPrefs? alertPrefs, this.seq = 1})
      : categories = categories ?? defaultCategories(),
        alertPrefs = alertPrefs ?? AlertPrefs(),
        accounts = accounts ?? [],
        entries = entries ?? [],
        recurring = recurring ?? [],
        limits = limits ?? {},
        memory = memory ?? {};

  int nextId() => seq++;

  Map<String, dynamic> toJson() => {
        'categories': categories.map((c) => c.toJson()).toList(), 'entries': entries.map((e) => e.toJson()).toList(),
        'recurring': recurring.map((r) => r.toJson()).toList(), 'limits': limits, 'memory': memory, 'seq': seq,
        'accounts': accounts.map((a) => a.toJson()).toList(), 'alertPrefs': alertPrefs.toJson(),
      };
  static Ledger fromJson(Map<String, dynamic> j) {
    final cats = ((j['categories'] as List?) ?? const []).map((e) => Category.fromJson((e as Map).cast<String, dynamic>())).toList();
    // Categorias padrão novas (de versões futuras) entram sem mexer nas da pessoa.
    for (final d in defaultCategories()) {
      if (!cats.any((c) => c.id == d.id)) cats.add(d);
    }
    return Ledger(
      categories: cats,
      entries: ((j['entries'] as List?) ?? const []).map((e) => Entry.fromJson((e as Map).cast<String, dynamic>())).toList(),
      recurring: ((j['recurring'] as List?) ?? const []).map((e) => Recurring.fromJson((e as Map).cast<String, dynamic>())).toList(),
      limits: ((j['limits'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', v as int)),
      memory: ((j['memory'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      accounts: ((j['accounts'] as List?) ?? const []).map((e) => CashAccount.fromJson((e as Map).cast<String, dynamic>())).toList(),
      alertPrefs: j['alertPrefs'] is Map ? AlertPrefs.fromJson((j['alertPrefs'] as Map).cast<String, dynamic>()) : null,
      seq: j['seq'] as int? ?? 1,
    );
  }

  Category? category(String id) => categories.where((c) => c.id == id).firstOrNull;
  List<Category> get expenseCategories => categories.where((c) => !c.income).toList();
  List<Category> get incomeCategories => categories.where((c) => c.income).toList();
}

// ───────── meses ─────────

String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
DateTime monthStart(String key) => DateTime(int.parse(key.substring(0, 4)), int.parse(key.substring(5, 7)), 1);
String addMonths(String key, int n) => monthKey(DateTime(monthStart(key).year, monthStart(key).month + n, 1));
int daysInMonthOf(String key) => DateTime(monthStart(key).year, monthStart(key).month + 1, 0).day;

/// Valor de cada parcela, em ordem. O resto da divisão vai na primeira, para a soma bater.
List<int> installmentAmounts(int total, int n) {
  final k = math.max(1, n), base = total ~/ k, rest = total - base * k;
  return [for (var i = 0; i < k; i++) base + (i == 0 ? rest : 0)];
}

/// Partes do lançamento que caem em [month], já divididas por parcela. Vazio se não contar nesse mês.
List<Split> splitsInMonth(Entry e, String month) {
  if (!e.active || !e.counts) return const [];
  final n = e.kind == EntryKind.expense ? math.max(1, e.installments) : 1;
  if (n == 1) return e.date.startsWith(month) ? e.splits : const [];
  final i = _monthDiff(e.month, month);
  if (i < 0 || i >= n) return const [];
  return [for (final s in e.splits) Split(s.categoryId, installmentAmounts(s.amount, n)[i])];
}

int _monthDiff(String from, String to) {
  final a = monthStart(from), b = monthStart(to);
  return (b.year - a.year) * 12 + b.month - a.month;
}

/// Resumo de um mês. Real = registrado; o que falta acontecer dos recorrentes fica em [pendingExpenses] e [pendingIncome].
class MonthSummary {
  final String month;
  final Map<String, int> spentBy; // inclui pagamentos de dívida em "dividas"
  final Map<String, int> incomeBy;
  final int debtPayments, transfers, cardPayments, pendingExpenses, pendingIncome;
  const MonthSummary({required this.month, required this.spentBy, required this.incomeBy, required this.debtPayments, required this.transfers, required this.cardPayments, required this.pendingExpenses, required this.pendingIncome});
  int get spent => spentBy.values.fold(0, (a, v) => a + v);
  int get income => incomeBy.values.fold(0, (a, v) => a + v);
}

MonthSummary summarize(Ledger l, List<Movement> debtHistory, String month) {
  final spent = <String, int>{}, inc = <String, int>{};
  var transfers = 0, cards = 0;
  for (final e in l.entries) {
    if (!e.active) continue;
    if (e.month == month && e.kind == EntryKind.transfer) transfers += e.amount;
    if (e.month == month && e.kind == EntryKind.cardPayment) cards += e.amount;
    for (final s in splitsInMonth(e, month)) {
      final into = e.kind == EntryKind.income ? inc : spent;
      into[s.categoryId] = (into[s.categoryId] ?? 0) + s.amount;
    }
  }
  final debt = debtHistory.where((h) => h.kind == MoveKind.payment && !h.reversed && h.date.startsWith(month)).fold(0, (a, h) => a + h.amount);
  if (debt > 0) spent[debtCategoryId] = (spent[debtCategoryId] ?? 0) + debt;
  var pendE = 0, pendI = 0;
  for (final o in pendingIn(l, month)) {
    if (o.recurring.kind == EntryKind.income) {
      pendI += o.recurring.amount;
    } else {
      pendE += o.recurring.amount;
    }
  }
  return MonthSummary(month: month, spentBy: spent, incomeBy: inc, debtPayments: debt, transfers: transfers, cardPayments: cards, pendingExpenses: pendE, pendingIncome: pendI);
}

/// Recorrentes com alguma ocorrência ainda não confirmada no mês, pela data da primeira pendente.
List<Recurring> pendingRecurring(Ledger l, String month) {
  final seen = <int>{};
  return [for (final o in pendingIn(l, month)) if (seen.add(o.recurring.id)) o.recurring];
}

// ───────── limites ─────────

enum LimitState { ok, attention, over }

class LimitPace {
  final String categoryId;
  final int limit, spent, daysLeft;
  final int projected; // no ritmo atual, até o fim do mês
  final LimitState state;
  const LimitPace(this.categoryId, this.limit, this.spent, this.daysLeft, this.projected, this.state);
  int get available => limit - spent;
  double get used => limit == 0 ? 0 : spent / limit;
}

/// Ritmo do gasto contra o limite. Atenção quando já passou de 80% ou quando o ritmo leva a passar do limite;
/// só olha o ritmo depois do 5º dia, para não alarmar com uma compra grande no começo do mês.
LimitPace limitPace(String categoryId, int limit, int spent, DateTime today, String month) {
  final dim = daysInMonthOf(month), current = monthKey(today) == month;
  final day = current ? today.day : dim;
  final left = current ? dim - day : 0;
  final projected = day == 0 ? spent : (spent * dim / day).round();
  final state = spent > limit
      ? LimitState.over
      : (spent >= limit * 0.8 || (current && day >= 5 && projected > limit))
          ? LimitState.attention
          : LimitState.ok;
  return LimitPace(categoryId, limit, spent, left, projected, state);
}

/// Mensagem de ajuda (não de bronca) para um limite em atenção ou estourado.
String limitMessage(LimitPace p, String categoryName, String Function(int) money) {
  final pct = (p.used * 100).round();
  final days = p.daysLeft == 1 ? 'Falta 1 dia' : 'Faltam ${p.daysLeft} dias';
  return switch (p.state) {
    LimitState.over => '$categoryName passou do limite em ${money(p.spent - p.limit)}. Dá para compensar em outra categoria ou ajustar o limite do próximo mês.',
    LimitState.attention when p.spent >= p.limit * 0.8 => 'Você já usou $pct% do limite de ${categoryName.toLowerCase()}. $days para terminar o mês. Restam ${money(p.available)}.',
    LimitState.attention => 'No ritmo atual, ${categoryName.toLowerCase()} chega a ${money(p.projected)} no mês, acima do limite de ${money(p.limit)}. Segurar um pouco agora evita apertar no fim.',
    LimitState.ok => 'Dentro do limite. Restam ${money(p.available)}.',
  };
}

// ───────── comparação entre meses ─────────

class CategoryTrend {
  final String categoryId;
  final int current, average; // média dos meses anteriores com registro
  final int monthsUsed;
  const CategoryTrend(this.categoryId, this.current, this.average, this.monthsUsed);
  int get delta => current - average;
}

/// Compara cada categoria do mês com a média dos [back] meses anteriores que têm algum gasto registrado.
/// Meses sem nenhum registro não entram na média (não são "gasto zero").
List<CategoryTrend> trends(Ledger l, List<Movement> debtHistory, String month, {int back = 3}) {
  final cur = summarize(l, debtHistory, month);
  final previous = [for (var i = 1; i <= back; i++) summarize(l, debtHistory, addMonths(month, -i))].where((s) => s.spent > 0).toList();
  final ids = {...cur.spentBy.keys, for (final s in previous) ...s.spentBy.keys};
  return [
    for (final id in ids)
      CategoryTrend(id, cur.spentBy[id] ?? 0, previous.isEmpty ? 0 : (previous.fold(0, (a, s) => a + (s.spentBy[id] ?? 0)) / previous.length).round(), previous.length),
  ]..sort((a, b) => b.delta.compareTo(a.delta));
}

// ───────── classificação aprendida ─────────

String normalizeDescription(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç', to = 'aaaaaeeeeiiiiooooouuuuc';
  final lower = s.trim().toLowerCase();
  final b = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Categoria sugerida pelo que a pessoa já escolheu antes: mesma descrição, senão a mesma primeira palavra.
/// Só sugere: quem decide é a pessoa, e o histórico não muda.
String? suggestCategory(Ledger l, String description, {required bool income}) {
  final n = normalizeDescription(description);
  if (n.isEmpty) return null;
  bool fits(String? id) => id != null && l.category(id)?.income == income;
  final exact = l.memory[n];
  if (fits(exact)) return exact;
  final first = n.split(' ').first;
  if (first.length < 3) return null;
  for (final e in l.memory.entries) {
    if (e.key.split(' ').first == first && fits(e.value)) return e.value;
  }
  return null;
}
