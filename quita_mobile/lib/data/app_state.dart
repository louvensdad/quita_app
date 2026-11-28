import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ThemeMode, ChangeNotifier;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/money.dart';
import '../domain/cash.dart';
import '../domain/decisions.dart';
import '../domain/engine.dart';
import '../domain/goals.dart';
import '../domain/insights.dart';
import '../domain/planning.dart';
import '../domain/ledger.dart';
import '../domain/model.dart';
import '../domain/reminders.dart';
import '../domain/savings.dart';
import 'account.dart';
import 'reminders_service.dart';

/// Armazenamento do estado. Interface separada para trocar por Drift/SQLite (fase seguinte) e para testes.
abstract class StateStore {
  Future<String?> read();
  Future<void> write(String json);
  Future<void> clear();
}

class PrefsStore implements StateStore {
  static const key = 'quita-mobile-v1';
  @override
  Future<String?> read() async => (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String json) async => (await SharedPreferences.getInstance()).setString(key, json);
  @override
  Future<void> clear() async => (await SharedPreferences.getInstance()).remove(key);
}

class MemoryStore implements StateStore {
  String? data;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String json) async => data = json;
  @override
  Future<void> clear() async => data = null;
}

typedef Clock = DateTime Function();

/// Estado do app no modo convidado (dados só neste aparelho). Toda alteração é persistida.
class AppState extends ChangeNotifier {
  AppState({StateStore? store, Clock? clock, DeviceServices? device, AccountService? account})
      : store = store ?? PrefsStore(),
        clock = clock ?? DateTime.now,
        device = device ?? MemoryDeviceServices(),
        account = account ?? AccountService(store: MemorySessionStore());

  final StateStore store;
  final Clock clock;
  /// Notificações locais e compartilhamento de arquivo.
  final DeviceServices device;
  /// Conta e sincronização. Sem provedor configurado, fica indisponível.
  final AccountService account;

  bool loaded = false;
  bool onboarded = false;
  bool demo = false;
  String name = '';
  ThemeMode themeMode = ThemeMode.system;
  bool privacy = false;
  Method method = Method.snow;
  Budget budget = Budget();
  List<Debt> debts = [];
  List<Movement> history = [];
  List<SavingsGoal> goals = [];
  List<SavingsMove> savingsMoves = [];
  SavingsPlan savingsPlan = SavingsPlan();
  List<Scenario> scenarios = [];
  List<Proposal> proposals = [];
  ReminderSettings reminders = const ReminderSettings();
  /// Lançamentos, categorias, recorrentes e limites. Só neste aparelho (a conta ainda não tem esses dados).
  Ledger ledger = Ledger();
  /// Identifica esta instalação nas chaves enviadas para a conta (`mobile:<id>:debt:3`). Gerado uma vez.
  String installId = '';
  int _seq = 1;

  static const maxScenarios = 20;

  DateTime get now => clock();
  String get today => isoDate(now);

  Future<void> load() async {
    try {
      final raw = await store.read();
      if (raw != null) _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Arquivo inválido: começa vazio, sem apagar o original até a pessoa salvar algo novo.
    }
    if (installId.isEmpty) installId = _newInstallId();
    loaded = true;
    notifyListeners();
    await _syncReminders();
  }

  Map<String, dynamic> toJson() => {
        'version': 3, 'onboarded': onboarded, 'demo': demo, 'name': name, 'theme': themeMode.name, 'privacy': privacy, 'method': method.name,
        'budget': budget.toJson(), 'debts': debts.map((d) => d.toJson()).toList(), 'history': history.map((h) => h.toJson()).toList(), 'seq': _seq,
        'goals': goals.map((g) => g.toJson()).toList(), 'savingsMoves': savingsMoves.map((m) => m.toJson()).toList(), 'savingsPlan': savingsPlan.toJson(),
        'scenarios': scenarios.map((x) => x.toJson()).toList(), 'proposals': proposals.map((x) => x.toJson()).toList(),
        'reminders': reminders.toJson(),
        'ledger': ledger.toJson(),
        'installId': installId,
      };

  void _fromJson(Map<String, dynamic> j) {
    onboarded = j['onboarded'] as bool? ?? false;
    demo = j['demo'] as bool? ?? false;
    name = j['name'] as String? ?? '';
    themeMode = ThemeMode.values.byName(j['theme'] as String? ?? 'system');
    privacy = j['privacy'] as bool? ?? false;
    method = Method.values.byName(j['method'] as String? ?? 'snow');
    budget = Budget.fromJson(j['budget'] as Map<String, dynamic>);
    debts = (j['debts'] as List).map((e) => Debt.fromJson(e as Map<String, dynamic>)).toList();
    history = (j['history'] as List).map((e) => Movement.fromJson(e as Map<String, dynamic>)).toList();
    _seq = j['seq'] as int? ?? 1;
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) => ((j[k] as List?) ?? const []).map((e) => f(e as Map<String, dynamic>)).toList();
    goals = list('goals', SavingsGoal.fromJson);
    savingsMoves = list('savingsMoves', SavingsMove.fromJson);
    savingsPlan = j['savingsPlan'] == null ? SavingsPlan() : SavingsPlan.fromJson(j['savingsPlan'] as Map<String, dynamic>);
    scenarios = list('scenarios', Scenario.fromJson);
    proposals = list('proposals', Proposal.fromJson);
    installId = j['installId'] as String? ?? installId;
    reminders = j['reminders'] == null ? const ReminderSettings() : ReminderSettings.fromJson(j['reminders'] as Map<String, dynamic>);
    ledger = j['ledger'] is Map ? Ledger.fromJson((j['ledger'] as Map).cast<String, dynamic>()) : Ledger();
  }

  void _clearExtras() {
    goals = [];
    savingsMoves = [];
    savingsPlan = SavingsPlan();
    scenarios = [];
    proposals = [];
    ledger = Ledger();
  }

  Future<void> _save() async {
    _planAlertPushes();
    notifyListeners();
    await store.write(jsonEncode(toJson()));
    await _syncReminders();
  }

  /// Reagenda os lembretes a cada mudança (pagamento registrado, dívida nova, configuração).
  /// Falha do sistema de notificações nunca impede salvar os dados.
  Future<void> _syncReminders() async {
    try {
      await device.replaceAll([...planReminders(debts, history, now, reminders), ..._alertPushes()]);
    } catch (_) {}
  }

  /// Liga, desliga ou ajusta os lembretes. Ao ligar, pede permissão; se negada, continua desligado e devolve false.
  Future<bool> setReminders(ReminderSettings r) async {
    if (r.enabled && !reminders.enabled) {
      final ok = await device.requestPermission();
      if (!ok) return false;
    }
    reminders = r;
    await _save();
    return true;
  }

  List<ReminderSpec> get plannedReminders => planReminders(debts, history, now, reminders);

  /// Compartilha os vencimentos como .ics para outro calendário. Valores só se a pessoa escolher.
  Future<void> shareIcs({required bool values}) =>
      device.shareFile('quita-vencimentos.ics', 'text/calendar', icsCalendar(debts, now, values: values), subject: 'Vencimentos do Quita');

  int _id() => _seq++;

  static String _newInstallId() {
    final r = math.Random.secure();
    return List.generate(12, (_) => r.nextInt(36).toRadixString(36)).join();
  }

  // ───────── início ─────────
  /// Dados demonstrativos da versão web original (não confirmados, identificados como exemplo).
  Future<void> startDemo() async {
    final t = today;
    demo = true;
    onboarded = true;
    budget = Budget(income: 420000, expenses: 230000, reserve: 25000, plan: 145000, incomeDay: 5);
    _seq = 1;
    debts = [
      Debt(id: _id(), name: 'Cartão Nubank', balance: 124000, rate: 12.5, minimum: 18000, dueDay: 22, createdAt: t),
      Debt(id: _id(), name: 'PicPay', balance: 238000, rate: 7.9, minimum: 22000, dueDay: 25, createdAt: t),
      Debt(id: _id(), name: 'Financiamento Caixa', balance: 670000, rate: 1.8, minimum: 35000, dueDay: 10, createdAt: t),
      Debt(id: _id(), name: 'Cartão de crédito', balance: 186000, rate: 9.5, minimum: 20000, dueDay: 28, createdAt: t),
    ];
    history = [];
    _clearExtras();
    final ago = isoDate(DateTime(now.year, now.month - 1, 10));
    final cur = monthKey(now);
    final reserve = SavingsGoal(id: _id(), name: 'Reserva de emergência', kind: GoalKind.reserve, target: 690000, icon: 'escudo', createdAt: t, priority: 0, monthly: 15000, bank: 'Poupança (exemplo)');
    final trip = SavingsGoal(id: _id(), name: 'Viagem', kind: GoalKind.goal, target: 150000, icon: 'viagem', createdAt: t, priority: 1, monthly: 7500, deadline: addMonths(cur, 8), bank: 'Conta digital (exemplo)');
    final car = SavingsGoal(id: _id(), name: 'Carro', kind: GoalKind.goal, target: 500000, icon: 'carro', createdAt: t, priority: 2, monthly: 2500, deadline: addMonths(cur, 36));
    goals = [reserve, trip, car];
    savingsMoves = [
      SavingsMove(id: _id(), goalId: reserve.id, amount: 100000, date: ago, createdAt: now.toIso8601String(), note: 'Exemplo'),
      SavingsMove(id: _id(), goalId: reserve.id, amount: 25000, date: t, createdAt: now.toIso8601String(), note: 'Exemplo'),
      SavingsMove(id: _id(), goalId: trip.id, amount: 80000, date: ago, createdAt: now.toIso8601String(), note: 'Exemplo'),
      SavingsMove(id: _id(), goalId: car.id, amount: 100000, date: ago, createdAt: now.toIso8601String(), note: 'Exemplo'),
    ];
    savingsPlan = SavingsPlan(monthly: 25000, rate: 0.8, months: 24);
    ledger = demoLedger(now);
    await _save();
  }

  /// Dados próprios: começa sem dívidas.
  Future<void> startOwn({required String name, required Budget budget}) async {
    demo = false;
    onboarded = true;
    this.name = name.trim();
    this.budget = budget;
    debts = [];
    history = [];
    _clearExtras();
    _seq = 1;
    await _save();
  }

  Future<void> eraseAll() async {
    await store.clear();
    onboarded = false;
    demo = false;
    name = '';
    budget = Budget();
    debts = [];
    history = [];
    method = Method.snow;
    _clearExtras();
    reminders = const ReminderSettings();
    _seq = 1;
    notifyListeners();
    await _syncReminders();
  }

  // ───────── preferências ─────────
  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await _save();
  }

  Future<void> togglePrivacy() async {
    privacy = !privacy;
    await _save();
  }

  Future<void> setName(String v) async {
    name = v.trim();
    await _save();
  }

  Future<void> setMethod(Method m) async {
    method = m;
    await _save();
  }

  Future<void> setBudget(Budget b) async {
    budget = b;
    await _save();
  }

  // ───────── dívidas ─────────
  Debt? debtById(int id) => debts.where((d) => d.id == id).firstOrNull;
  List<Debt> get openDebts => debts.where((d) => d.open).toList();

  Future<Debt> addDebt({required String name, required int balance, double? rate, required int minimum, int? dueDay, bool essential = false}) async {
    final d = Debt(id: _id(), name: name.trim(), balance: balance, rate: rate, minimum: minimum, dueDay: dueDay, essential: essential, createdAt: today);
    debts.add(d);
    await _save();
    return d;
  }

  /// Edita o cadastro. Se o saldo mudou, registra um ajuste (não é pagamento).
  Future<void> editDebt(Debt d, {required String name, required int balance, double? rate, required int minimum, int? dueDay, required bool essential}) async {
    final delta = balance - d.balance;
    d
      ..name = name.trim()
      ..rate = rate
      ..minimum = minimum
      ..dueDay = dueDay
      ..essential = essential;
    if (delta != 0) {
      d.balance = balance;
      history.add(Movement(id: _id(), debtId: d.id, debtName: d.name, kind: MoveKind.adjustment, amount: delta, date: today, note: 'Correção no cadastro', createdAt: now.toIso8601String()));
    }
    await _save();
  }

  /// Correção de saldo informada pelo credor. Não é pagamento.
  Future<void> adjustBalance(Debt d, int newBalance, {String? note}) async {
    final delta = newBalance - d.balance;
    if (delta == 0) return;
    d.balance = newBalance;
    history.add(Movement(id: _id(), debtId: d.id, debtName: d.name, kind: MoveKind.adjustment, amount: delta, date: today, note: note, createdAt: now.toIso8601String()));
    await _save();
  }

  Future<void> confirmBalance(Debt d) async {
    d.confirmedAt = today;
    await _save();
  }

  /// Registra um pagamento feito fora do app. Nunca acima do saldo.
  Future<Movement> registerPayment(Debt d, int amount, String date, {String? note}) async {
    final a = math.min(amount, d.balance);
    d.balance -= a;
    final m = Movement(id: _id(), debtId: d.id, debtName: d.name, kind: MoveKind.payment, amount: a, date: date, note: note, createdAt: now.toIso8601String());
    history.add(m);
    await _save();
    return m;
  }

  /// Desfaz por evento reversor: o original fica marcado e o saldo volta.
  Future<void> undo(Movement m) async {
    if (m.reversed || m.kind == MoveKind.reversal) return;
    final d = debtById(m.debtId);
    if (d != null) d.balance += m.kind == MoveKind.payment ? m.amount : -m.amount;
    m.reversed = true;
    history.add(Movement(id: _id(), debtId: m.debtId, debtName: m.debtName, kind: MoveKind.reversal, amount: m.amount, date: today, reverses: m.id, createdAt: now.toIso8601String()));
    await _save();
  }

  Future<void> deleteDebt(Debt d) async {
    debts.remove(d);
    await _save();
  }

  // ───────── guardar ─────────
  SavingsGoal? goalById(int id) => goals.where((g) => g.id == id).firstOrNull;
  int saved(int goalId) => savedIn(savingsMoves, goalId);
  int get savedTotal => goals.fold(0, (a, g) => a + saved(g.id));
  SavingsGoal? get reserveGoal => goals.where((g) => g.kind == GoalKind.reserve).firstOrNull;
  List<SavingsMove> movesFor(int goalId) => savingsMoves.where((m) => m.goalId == goalId).toList().reversed.toList();

  Future<SavingsGoal> addGoal({required String name, required GoalKind kind, required int target, required String icon, String? deadline, int priority = 1, int monthly = 0, String? bank}) async {
    final g = SavingsGoal(id: _id(), name: name.trim(), kind: kind, target: math.max(0, target), icon: icon, createdAt: today, deadline: deadline, priority: priority.clamp(0, 2), monthly: math.max(0, monthly), bank: _clean(bank));
    goals.add(g);
    await _save();
    return g;
  }

  Future<void> editGoal(SavingsGoal g, {required String name, required GoalKind kind, required int target, required String icon, String? deadline, int? priority, int? monthly, String? bank}) async {
    g
      ..name = name.trim()
      ..kind = kind
      ..target = math.max(0, target)
      ..icon = icon
      ..deadline = deadline
      ..priority = (priority ?? g.priority).clamp(0, 2)
      ..monthly = math.max(0, monthly ?? g.monthly)
      ..bank = _clean(bank);
    await _save();
  }

  static String? _clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

  /// Metas ordenadas por prioridade e depois pelo prazo mais próximo. A reserva fica fora (tem destaque próprio).
  List<SavingsGoal> get goalsByPriority => goals.where((g) => g != reserveGoal).toList()
    ..sort((a, b) {
      final p = a.priority.compareTo(b.priority);
      if (p != 0) return p;
      return (a.deadline ?? '9999').compareTo(b.deadline ?? '9999');
    });

  /// Soma das contribuições mensais planejadas. É plano, não dinheiro guardado.
  int plannedMonthly({SavingsGoal? except}) => goals.where((g) => g != except).fold(0, (a, g) => a + g.monthly);

  GoalProgress goalProgress(SavingsGoal g) => progressOf(g, saved(g.id), now);

  ReserveSuggestion? get reserveHint => reserveSuggestion(budget: budget, l: ledger, history: history, now: now);

  GoalDecision? decisionFor(SavingsGoal g, int amount) =>
      goalDecision(goal: g, saved: saved(g.id), amount: amount, debts: debts, budget: budget, method: method, otherGoalsMonthly: plannedMonthly(except: g), engine: engineDebts);

  /// Aplica a escolha: a contribuição da meta muda e, se parte do valor vai para as dívidas, o plano mensal sobe nesse valor.
  /// Pagamentos já registrados e compromissos existentes não mudam.
  Future<void> applyGoalChoice(SavingsGoal g, GoalChoice c) async {
    g.monthly = c.toGoal;
    if (c.toDebts > 0) budget.plan += c.toDebts;
    await _save();
  }

  /// Leva a soma das contribuições planejadas para a "reserva do mês" do orçamento, usada em "Quanto posso gastar".
  Future<void> useGoalsInBudget() async {
    budget.reserve = plannedMonthly();
    await _save();
  }

  /// Exclui a caixinha e os registros dela. O dinheiro de verdade continua onde a pessoa guardou.
  Future<void> deleteGoal(SavingsGoal g) async {
    goals.remove(g);
    savingsMoves.removeWhere((m) => m.goalId == g.id);
    await _save();
  }

  /// Registra um valor guardado (positivo) ou retirado (negativo). Devolve a mensagem de erro, se houver.
  Future<String?> moveSavings(SavingsGoal g, int amount, String date, {String? note}) async {
    if (amount == 0) return 'Informe um valor maior que zero.';
    if (amount < 0 && -amount > saved(g.id)) return 'Em "${g.name}" há ${brl(saved(g.id))} registrados. Não dá para retirar mais que isso.';
    savingsMoves.add(SavingsMove(id: _id(), goalId: g.id, amount: amount, date: date, createdAt: now.toIso8601String(), note: note));
    await _save();
    return null;
  }

  /// Desfaz por reversão. Recusa se a reversão deixaria a caixinha negativa (ex.: desfazer um depósito já retirado).
  Future<String?> undoSavings(SavingsMove m) async {
    if (m.reversed || m.isReversal) return null;
    if (saved(m.goalId) - m.amount < 0) return 'Desfazer deixaria a caixinha negativa. Desfaça antes a retirada mais recente.';
    m.reversed = true;
    savingsMoves.add(SavingsMove(id: _id(), goalId: m.goalId, amount: -m.amount, date: today, createdAt: now.toIso8601String(), reverses: m.id));
    await _save();
    return null;
  }

  Future<void> setSavingsPlan(SavingsPlan p) async {
    savingsPlan = p;
    await _save();
  }

  // ───────── lançamentos ─────────
  String get currentMonth => monthKey(now);
  MonthSummary summary(String month) => summarize(ledger, history, month);
  Category? category(String id) => ledger.category(id);

  /// Lançamentos registrados no mês (pela data), mais recentes primeiro.
  List<Entry> entriesIn(String month, {String? categoryId}) => ledger.entries
      .where((e) => e.active && e.month == month && (categoryId == null || e.splits.any((s) => s.categoryId == categoryId)))
      .toList()
    ..sort((a, b) => '${b.date}${b.createdAt}'.compareTo('${a.date}${a.createdAt}'));

  /// Compras parceladas de meses anteriores com parcela neste mês.
  List<Entry> earlierInstallmentsIn(String month) =>
      ledger.entries.where((e) => e.active && e.month != month && e.installments > 1 && splitsInMonth(e, month).isNotEmpty).toList();

  int? limitOf(String categoryId) => ledger.limits[categoryId];

  /// Valida um lançamento. Devolve a mensagem de erro, ou null.
  String? _checkEntry(EntryKind kind, int amount, String date, List<Split> splits, int installments) {
    if (amount <= 0) return 'Informe um valor maior que zero.';
    if (date.compareTo(today) > 0) return 'A data não pode ser no futuro. Gastos e receitas previstos ficam nos recorrentes.';
    final counts = kind == EntryKind.expense || kind == EntryKind.income;
    if (counts) {
      if (splits.isEmpty) return 'Escolha uma categoria.';
      if (splits.any((x) => x.amount <= 0)) return 'Cada parte precisa ter valor maior que zero.';
      if (splits.fold(0, (a, x) => a + x.amount) != amount) return 'As partes somam ${brl(splits.fold(0, (a, x) => a + x.amount))}, e o valor é ${brl(amount)}.';
      if (splits.any((x) => category(x.categoryId) == null || category(x.categoryId)!.income != (kind == EntryKind.income))) return 'Categoria inválida para este tipo.';
    }
    if (installments < 1 || installments > 48) return 'Use de 1 a 48 parcelas.';
    return null;
  }

  void _learn(String description, List<Split> splits) {
    final n = normalizeDescription(description);
    if (n.isNotEmpty && splits.length == 1) ledger.memory[n] = splits.first.categoryId;
  }

  /// Registra um lançamento. Devolve (lançamento, null) ou (null, erro).
  Future<(Entry?, String?)> addEntry({required EntryKind kind, required int amount, required String date, String description = '', PayMethod method = PayMethod.debit, List<Split> splits = const [], int installments = 1, int? recurringId}) async {
    final counts = kind == EntryKind.expense || kind == EntryKind.income;
    final n = kind == EntryKind.expense && method == PayMethod.credit ? installments : 1;
    final err = _checkEntry(kind, amount, date, counts ? splits : const [], n);
    if (err != null) return (null, err);
    final e = Entry(id: ledger.nextId(), kind: kind, amount: amount, date: date, description: description.trim(), method: method, splits: counts ? splits : const [], installments: n, recurringId: recurringId, createdAt: now.toIso8601String());
    ledger.entries.add(e);
    if (counts) _learn(description, splits);
    await _save();
    return (e, null);
  }

  /// Corrige um lançamento (decisão da pessoa, não do app). A correção ensina a sugestão para os próximos;
  /// os outros lançamentos com a mesma descrição não mudam.
  Future<String?> editEntry(Entry e, {required EntryKind kind, required int amount, required String date, required String description, required PayMethod method, required List<Split> splits, required int installments}) async {
    final counts = kind == EntryKind.expense || kind == EntryKind.income;
    final n = kind == EntryKind.expense && method == PayMethod.credit ? installments : 1;
    final err = _checkEntry(kind, amount, date, counts ? splits : const [], n);
    if (err != null) return err;
    e
      ..kind = kind
      ..amount = amount
      ..date = date
      ..description = description.trim()
      ..method = method
      ..splits = counts ? splits : const []
      ..installments = n;
    if (counts) _learn(description, splits);
    await _save();
    return null;
  }

  /// Remove da contagem, guardando o registro para desfazer.
  Future<void> voidEntry(Entry e) async {
    e.voidedAt = now.toIso8601String();
    await _save();
  }

  Future<void> restoreEntry(Entry e) async {
    e.voidedAt = null;
    await _save();
  }

  Future<Recurring> addRecurring({required EntryKind kind, required String description, required String categoryId, required int amount, required int day, PayMethod method = PayMethod.debit, Freq freq = Freq.monthly, int? day2, String? date}) async {
    final r = Recurring(id: ledger.nextId(), kind: kind, description: description.trim(), categoryId: categoryId, amount: amount, day: day.clamp(1, freq == Freq.weekly ? 7 : 31), method: method, freq: freq, day2: day2?.clamp(1, 31), date: date);
    ledger.recurring.add(r);
    await _save();
    return r;
  }

  Future<void> editRecurring(Recurring r, {required String description, required String categoryId, required int amount, required int day, required PayMethod method, required bool active, Freq? freq, int? day2, String? date}) async {
    final f = freq ?? r.freq;
    r
      ..description = description.trim()
      ..categoryId = categoryId
      ..amount = amount
      ..freq = f
      ..day = day.clamp(1, f == Freq.weekly ? 7 : 31)
      ..day2 = day2?.clamp(1, 31)
      ..date = date
      ..method = method
      ..active = active;
    await _save();
  }

  /// "Acontece todo mês": cria o recorrente a partir de um lançamento já registrado e liga os dois.
  Future<Recurring?> repeatMonthly(Entry e) async {
    if (!e.counts || e.splits.length != 1 || e.installments > 1) return null;
    final c = e.splits.first.categoryId;
    final r = Recurring(id: ledger.nextId(), kind: e.kind, description: e.description.isEmpty ? (category(c)?.name ?? 'Recorrente') : e.description, categoryId: c, amount: e.amount, day: parseIso(e.date).day, method: e.method);
    ledger.recurring.add(r);
    e.recurringId = r.id;
    await _save();
    return r;
  }

  /// Exclui o recorrente. Lançamentos já confirmados continuam.
  Future<void> deleteRecurring(Recurring r) async {
    ledger.recurring.remove(r);
    await _save();
  }

  /// Confirma o recorrente no mês: vira lançamento real, com a data e o valor que de fato aconteceram.
  Future<(Entry?, String?)> confirmRecurring(Recurring r, {required int amount, required String date}) =>
      addEntry(kind: r.kind, amount: amount, date: date, description: r.description, method: r.method, splits: [Split(r.categoryId, amount)], recurringId: r.id);

  Future<Category> addCategory(String name, {required String icon, bool income = false}) async {
    final c = Category(id: 'c${ledger.nextId()}', name: name.trim(), icon: icon, income: income);
    ledger.categories.add(c);
    await _save();
    return c;
  }

  Future<void> renameCategory(Category c, String name, String icon) async {
    c
      ..name = name.trim()
      ..icon = icon;
    await _save();
  }

  /// Só categorias criadas pela pessoa e sem uso. Devolve a mensagem de erro, ou null.
  Future<String?> deleteCategory(Category c) async {
    if (c.builtIn) return 'As categorias padrão não podem ser excluídas.';
    final used = ledger.entries.where((e) => e.active && e.splits.any((s) => s.categoryId == c.id)).length + ledger.recurring.where((r) => r.categoryId == c.id).length;
    if (used > 0) return '"${c.name}" está em $used ${used == 1 ? 'registro' : 'registros'}. Mude a categoria deles antes de excluir.';
    ledger.categories.remove(c);
    ledger.limits.remove(c.id);
    ledger.memory.removeWhere((_, v) => v == c.id);
    await _save();
    return null;
  }

  /// Limite mensal da categoria; null ou zero remove.
  Future<void> setLimit(String categoryId, int? cents) async {
    if (cents == null || cents <= 0) {
      ledger.limits.remove(categoryId);
    } else {
      ledger.limits[categoryId] = cents;
    }
    await _save();
  }

  List<LimitPace> limitsIn(String month) {
    final s = summary(month);
    return [for (final e in ledger.limits.entries) limitPace(e.key, e.value, s.spentBy[e.key] ?? 0, now, month)];
  }

  List<CategoryTrend> trendsIn(String month) => trends(ledger, history, month);

  // ───────── dinheiro disponível ─────────
  List<CashAccount> get accounts => ledger.accounts;

  /// Guardado registrado no mês nas caixinhas (só entradas; retiradas e reversões não contam como guardar).
  int get savedThisMonth => savingsMoves.where((m) => m.amount > 0 && !m.reversed && !m.isReversal && m.date.startsWith(currentMonth)).fold(0, (a, m) => a + m.amount);

  CashOutlook get cashOutlook => outlook(l: ledger, accounts: accounts, debts: debts, debtHistory: history, budget: budget, reserveSavedThisMonth: savedThisMonth, now: now);

  Future<CashAccount> addAccount({required String name, required AccountKind kind, required int balance, bool counts = true}) async {
    final a = CashAccount(id: ledger.nextId(), name: name.trim(), kind: kind, balance: balance, updatedAt: now.toIso8601String(), counts: counts);
    ledger.accounts.add(a);
    await _save();
    return a;
  }

  /// Atualiza o saldo informado. Os lançamentos anteriores deixam de ajustar a estimativa: o saldo novo já os inclui.
  Future<void> updateAccount(CashAccount a, {required String name, required AccountKind kind, required int balance, required bool counts}) async {
    final changed = balance != a.balance;
    a
      ..name = name.trim()
      ..kind = kind
      ..counts = counts;
    if (changed) {
      a
        ..balance = balance
        ..updatedAt = now.toIso8601String();
    }
    await _save();
  }

  /// Confirma que o saldo continua o mesmo hoje.
  Future<void> confirmAccount(CashAccount a, int balance) async {
    a
      ..balance = balance
      ..updatedAt = now.toIso8601String();
    await _save();
  }

  Future<void> deleteAccount(CashAccount a) async {
    ledger.accounts.remove(a);
    await _save();
  }

  // ───────── simular ─────────
  Scenario get currentScenario => Scenario(monthly: budget.plan, method: method);

  Future<String?> saveScenario(Scenario s, String name) async {
    if (scenarios.length >= maxScenarios) return 'Limite de $maxScenarios cenários. Apague um antes.';
    scenarios.insert(0, s.copy(id: _id(), name: name.trim().isEmpty ? 'Cenário de ${brDate(today)}' : name.trim(), createdAt: today));
    await _save();
    return null;
  }

  Future<void> deleteScenario(Scenario s) async {
    scenarios.removeWhere((x) => x.id == s.id);
    await _save();
  }

  /// Aplica só o valor mensal e a estratégia. Extra e eventos continuam hipotéticos.
  Future<void> applyScenario(Scenario s) async {
    budget.plan = math.max(0, s.monthly);
    method = s.method;
    await _save();
  }

  // ───────── negociar ─────────
  Future<void> addProposal(Proposal p) async {
    proposals.insert(0, Proposal(id: _id(), debtId: p.debtId, debtName: p.debtName, date: today, cash: p.cash, entry: p.entry, parcel: p.parcel, installments: p.installments, note: p.note));
    await _save();
  }

  Future<void> deleteProposal(Proposal p) async {
    proposals.removeWhere((x) => x.id == p.id);
    await _save();
  }

  // ───────── cópia dos dados ─────────
  /// Cópia completa em JSON (sem segredos: o modo convidado não guarda credenciais).
  String exportJson() => const JsonEncoder.withIndent('  ').convert({...toJson(), 'app': 'quita-mobile', 'exportedAt': now.toIso8601String()});

  /// Lê uma cópia e descreve o que entraria, sem mudar nada. null se o texto não for uma cópia válida do Quita.
  ImportPreview? previewImport(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      if (j['debts'] is! List || j['budget'] is! Map) return null;
      final other = AppState(store: MemoryStore(), clock: clock).._fromJson(j);
      final names = debts.map((d) => _norm(d.name)).toSet();
      final dup = other.debts.where((d) => names.contains(_norm(d.name))).map((d) => d.name).toList();
      return ImportPreview(other, dup, ledgerIncluded: j['ledger'] is Map);
    } catch (_) {
      return null;
    }
  }

  /// Substitui tudo pelo conteúdo da cópia.
  Future<void> applyImport(ImportPreview p) async {
    final o = p.state;
    onboarded = true;
    demo = o.demo;
    name = o.name;
    method = o.method;
    budget = o.budget;
    debts = o.debts;
    history = o.history;
    goals = o.goals;
    savingsMoves = o.savingsMoves;
    savingsPlan = o.savingsPlan;
    scenarios = o.scenarios;
    proposals = o.proposals;
    // Cópia antiga (sem lançamentos) não apaga os lançamentos deste aparelho.
    if (p.ledgerIncluded) ledger = o.ledger;
    _seq = math.max(o._seq, _maxId() + 1);
    await _save();
  }

  int _maxId() => [0, ...debts.map((d) => d.id), ...history.map((h) => h.id), ...goals.map((g) => g.id), ...savingsMoves.map((m) => m.id), ...scenarios.map((s) => s.id), ...proposals.map((p) => p.id)].reduce(math.max);
  static String _norm(String s) => s.trim().toLowerCase();


  // ───────── derivados ─────────
  /// Dívidas para o motor. O nível da estratégia inteligente vai junto (as outras estratégias o ignoram).
  List<EngineDebt> get engineDebts {
    final r = smartRanks;
    return debts.map((d) => d.toEngine(tier: r[d.id]?.tier ?? 5)).toList();
  }

  PlanInputs get planInputs => PlanInputs(l: ledger, history: history, budget: budget, debts: debts, engine: engineDebts, method: method, goals: goals, savedOf: saved, moves: savingsMoves, cash: cashOutlook, now: now);

  Map<int, SmartReason> get smartRanks => smartRank(debts: debts, history: history, proposals: proposals, budget: budget, now: now);
  int get totalOpen => openDebts.fold(0, (a, d) => a + d.balance);
  int get minimums => openDebts.fold(0, (a, d) => a + d.minimum);
  int get paidTotal => history.where((h) => h.kind == MoveKind.payment && !h.reversed).fold(0, (a, h) => a + h.amount);
  /// Progresso real de redução por pagamentos. null sem base histórica (nenhum pagamento registrado).
  double? get progress => paidTotal > 0 ? paidTotal / (paidTotal + totalOpen) * 100 : null;
  SimResult get sim => simulate(engineDebts, budget.plan, method);
  SimResult simFor(Method m) => simulate(engineDebts, budget.plan, m);
  /// Todos os avisos calculados, sem filtro (o mais grave primeiro).
  List<QuitaAlert> get allAlerts {
    final first = sim.events.isEmpty ? null : debtById(sim.events.first.id)?.name;
    return [...alerts(debts, budget, history, now), ...spendingAlerts(l: ledger, history: history, budget: budget, cash: cashOutlook, now: now, priority: first), ...goalAlerts(goals, saved, now)]
      ..sort((a, b) => a.level.index.compareTo(b.level.index));
  }

  /// Avisos que a pessoa escolheu receber e ainda não dispensou (ou que mudaram desde que dispensou).
  List<QuitaAlert> get alertList => allAlerts.where(ledger.alertPrefs.shows).toList();

  AlertPrefs get alertPrefs => ledger.alertPrefs;

  /// "Entendi": some até os números do aviso mudarem.
  Future<void> dismissAlert(QuitaAlert a) async {
    alertPrefs.dismissed[a.id] = a.signature;
    await _save();
  }

  Future<void> restoreDismissed() async {
    alertPrefs.dismissed.clear();
    await _save();
  }

  Future<void> setAlertGroup(AlertGroup g, bool on) async {
    if (on) {
      alertPrefs.off.remove(g);
    } else {
      alertPrefs.off.add(g);
    }
    await _save();
  }

  Future<void> setAlertMinLevel(AlertLevel l) async {
    alertPrefs.minLevel = l;
    await _save();
  }

  Future<void> setPushImportant(bool on) async {
    alertPrefs.pushImportant = on;
    await _save();
  }

  /// Avisos importantes que viram notificação: uma vez por situação (id + assinatura). Usa a permissão dos lembretes.
  /// Agenda no horário dos lembretes, ou em 30 minutos se esse horário já passou e ainda não é noite.
  void _planAlertPushes() {
    final p = alertPrefs;
    p.pushed.removeWhere((_, iso) => now.difference(DateTime.tryParse(iso) ?? now).inDays > 60);
    if (!p.pushImportant || !reminders.enabled) return;
    for (final a in alertList.where((a) => a.level == AlertLevel.danger && a.group == AlertGroup.cash)) {
      final key = '${a.id}|${a.signature}';
      if (p.pushed.containsKey(key)) continue;
      final at = DateTime(now.year, now.month, now.day, reminders.hour);
      final when = now.isBefore(at) ? at : now.hour < 20 ? now.add(const Duration(minutes: 30)) : at.add(const Duration(days: 1));
      p.pushed[key] = when.toIso8601String();
    }
  }

  List<ReminderSpec> _alertPushes() {
    if (!alertPrefs.pushImportant || !reminders.enabled) return const [];
    final visible = {for (final a in alertList) '${a.id}|${a.signature}': a};
    final out = <ReminderSpec>[];
    var i = 0;
    for (final MapEntry(key: key, value: iso) in alertPrefs.pushed.entries) {
      final a = visible[key];
      final when = DateTime.tryParse(iso);
      if (a == null || when == null || !when.isAfter(now)) continue;
      // Sem valores: a notificação aparece na tela bloqueada.
      out.add(ReminderSpec(900000 + i++, when, a.title, 'Abra o Quita para ver o que vence antes do próximo recebimento.', 'money'));
    }
    return out;
  }
  DebtStatus statusOf(Debt d) => debtStatus(d, history, now);
  List<Movement> historyFor(int debtId) => history.where((h) => h.debtId == debtId).toList().reversed.toList();
}

/// O que uma cópia traria, para a pessoa revisar antes de substituir.
class ImportPreview {
  ImportPreview(this.state, this.duplicates, {this.ledgerIncluded = false});
  final AppState state;
  /// A cópia traz lançamentos (versão 3 em diante). Sem isso, os lançamentos daqui ficam.
  final bool ledgerIncluded;
  /// Dívidas da cópia com o mesmo nome de uma já cadastrada aqui.
  final List<String> duplicates;
  int get debts => state.debts.length;
  int get movements => state.history.length;
  int get goals => state.goals.length;
}

/// Lançamentos de exemplo (modo demonstração): três meses, com recorrentes, parcelada, transferência e fatura.
/// Datas nunca passam de hoje.
Ledger demoLedger(DateTime now) {
  final l = Ledger();
  String d(int monthsAgo, int day) {
    final first = DateTime(now.year, now.month - monthsAgo, 1);
    final dim = DateTime(first.year, first.month + 1, 0).day;
    final dd = monthsAgo == 0 ? math.min(day, now.day) : math.min(day, dim);
    return isoDate(DateTime(first.year, first.month, dd));
  }
  final created = now.toIso8601String();
  final salary = Recurring(id: l.nextId(), kind: EntryKind.income, description: 'Salário', categoryId: 'salario', amount: 420000, day: 5, method: PayMethod.pix);
  final rent = Recurring(id: l.nextId(), kind: EntryKind.expense, description: 'Aluguel', categoryId: 'moradia', amount: 120000, day: 10, method: PayMethod.boleto);
  final stream = Recurring(id: l.nextId(), kind: EntryKind.expense, description: 'Streaming', categoryId: 'assinaturas', amount: 3990, day: 15, method: PayMethod.credit);
  l.recurring.addAll([salary, rent, stream]);
  void add(int ago, int day, EntryKind k, int amount, String desc, String? cat, {PayMethod m = PayMethod.debit, int inst = 1, int? rec}) => l.entries.add(Entry(
        id: l.nextId(), kind: k, amount: amount, date: d(ago, day), description: desc, method: m,
        splits: cat == null ? const [] : [Split(cat, amount)], installments: inst, recurringId: rec, createdAt: created));
  for (final ago in [3, 2, 1]) {
    add(ago, 5, EntryKind.income, 420000, 'Salário', 'salario', m: PayMethod.pix, rec: salary.id);
    add(ago, 10, EntryKind.expense, 120000, 'Aluguel', 'moradia', m: PayMethod.boleto, rec: rent.id);
    add(ago, 15, EntryKind.expense, 3990, 'Streaming', 'assinaturas', m: PayMethod.credit, rec: stream.id);
    add(ago, 8, EntryKind.expense, 31000 + ago * 1500, 'Mercado', 'alimentacao');
    add(ago, 18, EntryKind.expense, 9000 + ago * 2000, 'Restaurante', 'alimentacao', m: PayMethod.credit);
    add(ago, 12, EntryKind.expense, 22000, 'Combustível', 'transporte');
    add(ago, 20, EntryKind.expense, 8000, 'Cinema e lanche', 'lazer', m: PayMethod.pix);
    add(ago, 25, EntryKind.cardPayment, 52000, 'Fatura do cartão', null);
  }
  add(2, 14, EntryKind.expense, 120000, 'Celular novo', 'compras', m: PayMethod.credit, inst: 6);
  add(0, 5, EntryKind.income, 420000, 'Salário', 'salario', m: PayMethod.pix, rec: salary.id);
  add(0, 6, EntryKind.expense, 38000, 'Mercado', 'alimentacao');
  add(0, 9, EntryKind.expense, 16500, 'Restaurante', 'alimentacao', m: PayMethod.credit);
  add(0, 11, EntryKind.expense, 9000, 'Farmácia', 'saude', m: PayMethod.pix);
  add(0, 12, EntryKind.expense, 14000, 'Combustível', 'transporte');
  add(0, 7, EntryKind.transfer, 25000, 'Para a conta da reserva', null, m: PayMethod.pix);
  l.limits.addAll({'alimentacao': 60000, 'transporte': 25000, 'lazer': 15000});
  l.recurring.add(Recurring(id: l.nextId(), kind: EntryKind.expense, description: 'Conta de luz', categoryId: 'moradia', amount: 18000, day: 1, freq: Freq.once, date: isoDate(now.add(const Duration(days: 4))), method: PayMethod.boleto));
  l.accounts.addAll([
    CashAccount(id: l.nextId(), name: 'Conta corrente', kind: AccountKind.checking, balance: 295000, updatedAt: created),
    CashAccount(id: l.nextId(), name: 'Poupança da reserva', kind: AccountKind.savings, balance: 125000, updatedAt: created, counts: false),
  ]);
  for (final w in ['mercado', 'restaurante', 'combustivel', 'farmacia', 'aluguel', 'streaming', 'salario']) {
    final e = l.entries.where((x) => normalizeDescription(x.description) == w && x.splits.isNotEmpty).firstOrNull;
    if (e != null) l.memory[w] = e.splits.first.categoryId;
  }
  return l;
}
