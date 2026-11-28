/// Simular e Negociar: cenários hipotéticos e propostas de acordo. Nada aqui altera saldos ou pagamentos.
library;

import 'dart:math' as math;

import 'engine.dart';
import 'model.dart';

/// Evento de um cenário: entrada (bico) ou saída (imprevisto, queda de renda) a partir do mês [from], por [len] meses.
class LabEvent {
  final bool inflow;
  final int amount, from, len; // centavos; meses (1 = mês atual)
  const LabEvent({required this.inflow, required this.amount, required this.from, required this.len});
  String get label => '${inflow ? 'Entrada' : 'Saída'} · mês $from${len > 1 ? ' por $len meses' : ''}';
  Adjustment toAdjustment() {
    final f = math.max(1, from).toInt();
    return Adjustment(from: f, to: f + math.max(1, len).toInt() - 1, amount: (inflow ? 1 : -1) * math.max(0, amount));
  }

  Map<String, dynamic> toJson() => {'inflow': inflow, 'amount': amount, 'from': from, 'len': len};
  static LabEvent fromJson(Map<String, dynamic> j) => LabEvent(inflow: j['inflow'] as bool, amount: j['amount'] as int, from: j['from'] as int, len: j['len'] as int);
}

/// Atalhos do kit: bico extra, pagamento extra, imprevisto e queda de renda.
enum LabPreset { gig, extraPayment, emergency, incomeDrop }

String presetLabel(LabPreset p) => switch (p) {
      LabPreset.gig => 'Bico extra',
      LabPreset.extraPayment => 'Pagamento extra',
      LabPreset.emergency => 'Imprevisto',
      LabPreset.incomeDrop => 'Queda de renda',
    };

class Scenario {
  final int id;
  String name;
  int monthly, extra; // valor mensal do plano e pagamento extra único, em centavos
  Method method;
  List<LabEvent> events;
  final String createdAt;
  Scenario({this.id = 0, this.name = '', required this.monthly, this.extra = 0, required this.method, List<LabEvent>? events, this.createdAt = ''}) : events = events ?? [];
  Scenario copy({int? id, String? name, String? createdAt}) =>
      Scenario(id: id ?? this.id, name: name ?? this.name, monthly: monthly, extra: extra, method: method, events: [...events], createdAt: createdAt ?? this.createdAt);
  List<Adjustment> get adjustments => events.map((e) => e.toAdjustment()).toList();
  SimResult run(List<EngineDebt> debts) => simulate(debts, monthly, method, extra: extra, adjustments: adjustments);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'monthly': monthly, 'extra': extra, 'method': method.name, 'events': events.map((e) => e.toJson()).toList(), 'createdAt': createdAt};
  static Scenario fromJson(Map<String, dynamic> j) => Scenario(
      id: j['id'] as int, name: j['name'] as String, monthly: j['monthly'] as int, extra: j['extra'] as int? ?? 0, method: Method.values.byName(j['method'] as String),
      events: (j['events'] as List).map((e) => LabEvent.fromJson(e as Map<String, dynamic>)).toList(), createdAt: j['createdAt'] as String? ?? '');
}

/// Aplica um atalho a um cenário. Valores de partida do kit; a pessoa ajusta depois.
void applyPreset(Scenario s, LabPreset p) {
  switch (p) {
    case LabPreset.gig:
      s.events.add(const LabEvent(inflow: true, amount: 20000, from: 1, len: 3));
    case LabPreset.extraPayment:
      s.extra += 50000;
    case LabPreset.emergency:
      s.events.add(const LabEvent(inflow: false, amount: 40000, from: 1, len: 1));
    case LabPreset.incomeDrop:
      s.events.add(const LabEvent(inflow: false, amount: 50000, from: 2, len: 2));
  }
}

/// Proposta recebida de um credor, guardada só como registro. O app nunca aceita nada pela pessoa.
class Proposal {
  final int id, debtId;
  final String debtName, date;
  final int cash, entry, parcel, installments; // centavos; parcelas
  final String? note;
  Proposal({required this.id, required this.debtId, required this.debtName, required this.date, this.cash = 0, this.entry = 0, this.parcel = 0, this.installments = 0, this.note});
  String get summary => [
        if (cash > 0) 'à vista',
        if (parcel > 0) '${entry > 0 ? 'entrada + ' : ''}${installments}x',
      ].join(' e ');
  Map<String, dynamic> toJson() => {'id': id, 'debtId': debtId, 'debtName': debtName, 'date': date, 'cash': cash, 'entry': entry, 'parcel': parcel, 'installments': installments, 'note': note};
  static Proposal fromJson(Map<String, dynamic> j) => Proposal(
      id: j['id'] as int, debtId: j['debtId'] as int, debtName: j['debtName'] as String, date: j['date'] as String, cash: j['cash'] as int? ?? 0,
      entry: j['entry'] as int? ?? 0, parcel: j['parcel'] as int? ?? 0, installments: j['installments'] as int? ?? 0, note: j['note'] as String?);
}

class NegotiationResult {
  final int room; // quanto cabe por mês para esta dívida depois das outras parcelas
  final int installmentTotal; // entrada + parcelas
  final double? discount; // % do saldo atual na proposta à vista
  final double? monthlyRate, annualRate; // juros implícitos do parcelado contra o à vista
  final bool parcelFits;
  final AgreementComparison comparison;
  final String? cheaper; // 'à vista' | 'parcelado' | null
  const NegotiationResult(this.room, this.installmentTotal, this.discount, this.monthlyRate, this.annualRate, this.parcelFits, this.comparison, this.cheaper);
}

/// Compara a proposta com a situação atual. Mesma regra da versão web.
NegotiationResult? evaluateNegotiation(Debt debt, List<Debt> debts, Budget budget, Method method, {int cash = 0, int entry = 0, int parcel = 0, int installments = 1}) {
  if (cash <= 0 && parcel <= 0) return null;
  final n = installments.clamp(1, 600);
  final others = debts.where((d) => d.open && d.id != debt.id).fold(0, (a, d) => a + d.minimum);
  final room = math.max(0, budget.available - others);
  final instTotal = parcel > 0 ? entry + parcel * n : 0;
  final discount = cash > 0 && debt.balance > 0 ? (1 - cash / debt.balance) * 100 : null;
  final pv = cash - entry;
  final rate = cash > 0 && parcel > 0 && pv > 0 ? impliedRate(pv.toDouble(), parcel.toDouble(), n) : null;
  final annual = rate == null ? null : (math.pow(1 + rate / 100, 12) - 1) * 100;
  final c = compareAgreement(debts.map((d) => d.toEngine()).toList(), debt.id, entry: entry, parcel: parcel, installments: n, cash: cash, budget: budget.plan, method: method);
  String? cheaper;
  if (c.base.ok && c.installment != null && c.cash != null && c.installment!.ok && c.cash!.ok) cheaper = c.cash!.cost <= c.installment!.cost ? 'à vista' : 'parcelado';
  return NegotiationResult(room, instTotal, discount, rate, annual?.toDouble(), parcel <= 0 || parcel <= room, c, cheaper);
}

/// Mensagem editável para enviar pelo canal oficial do credor. Nada é enviado pelo app.
String negotiationMessage(String debtName, {int cash = 0, int entry = 0, int parcel = 0, int installments = 1, required String Function(int) money}) {
  final parts = ['Olá! Quero negociar minha dívida referente a $debtName.', 'Vocês podem informar o saldo atualizado, uma proposta para quitação à vista e uma opção parcelada?'];
  if (cash > 0 || parcel > 0) {
    final a = cash > 0 ? 'uma proposta à vista de ${money(cash)}' : '';
    final b = parcel > 0 ? 'uma proposta parcelada de ${entry > 0 ? '${money(entry)} de entrada mais ' : ''}$installments parcelas de ${money(parcel)}' : '';
    parts.add('Recebi $a${a.isNotEmpty && b.isNotEmpty ? ' e ' : ''}$b. Posso receber essas condições por escrito?');
  }
  parts.add('Preciso do custo total, das condições do desconto e do que acontece se uma parcela atrasar. Também quero o comprovante de quitação ao final. Obrigado.');
  return parts.join(' ');
}

const negotiationQuestions = [
  ('Qual é o valor final para encerrar a dívida?', 'Peça o saldo de quitação e todos os custos por escrito.'),
  ('O que acontece se uma parcela atrasar?', 'Confira se o desconto some e quais multas passam a valer.'),
  ('A proposta resolve o contrato inteiro?', 'Confirme o que será quitado e que você receberá o comprovante de quitação.'),
  ('Posso quitar antes e ter desconto nos juros?', 'Pergunte pela redução proporcional de juros na antecipação.'),
];
