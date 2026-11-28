import 'package:flutter_test/flutter_test.dart';
import 'package:quita/core/money.dart';
import 'package:quita/domain/engine.dart';
import 'package:quita/domain/model.dart';

/// Valores em reais nos testes para ficar igual ao engine.test.cjs; convertidos para centavos.
int c(num reais) => (reais * 100).round();
EngineDebt debt(int id, num balance, double? rate, [num minimum = 0, bool essential = false, bool fixed = false]) =>
    EngineDebt(id: id, name: 'Dívida $id', balance: c(balance), rate: rate, minimum: c(minimum), essential: essential, fixed: fixed);

void main() {
  group('motor (porte dos 22 cenários do engine.test.cjs)', () {
    test('zero juros e pagamento exato', () {
      final r = simulate([debt(1, 1000, 0)], c(100), Method.snow);
      expect(r.months, 10);
      expect(r.interest, 0);
      expect(r.ok, isTrue);
      expect(r.schedule.fold(0, (s, x) => s + x.paid), c(1000));
    });
    test('juros iguais ao pagamento: sem amortização', () {
      final r = simulate([debt(1, 1000, 10)], c(100), Method.snow);
      expect(r.ok, isFalse);
      expect(r.months, 600);
    });
    test('pagamento acima do saldo não cria saldo negativo', () {
      final r = simulate([debt(1, 1000, 10)], c(1100), Method.snow);
      expect(r.months, 1);
      expect(r.interest, c(100));
    });
    test('extra imediato', () {
      final r = simulate([debt(1, 1000, 0)], c(100), Method.snow, extra: c(500));
      expect(r.months, 5);
      expect(r.points.first, c(500));
    });
    test('imprevisto limitado a zero no primeiro mês', () {
      final r = simulate([debt(1, 1000, 0)], c(100), Method.snow, shock: c(300));
      expect(r.months, 11);
      expect(r.schedule.first.paid, 0);
    });
    test('extra quita tudo na hora', () {
      final r = simulate([debt(1, 1000, 10)], c(100), Method.snow, extra: c(2000));
      expect(r.months, 0);
      expect(r.interest, 0);
      expect(r.ok, isTrue);
    });
    test('essencial prevalece na ordem', () {
      expect(order([debt(1, 100, 10), debt(2, 500, 1, 0, true)], Method.avalanche).map((d) => d.id), [2, 1]);
    });
    final ds = [debt(1, 600, 1, 30), debt(2, 2000, 15, 100)];
    test('avalanche custa menos juros que bola de neve', () {
      expect(simulate(ds, c(400), Method.avalanche).interest, lessThan(simulate(ds, c(400), Method.snow).interest));
      expect(ds.first.balance, c(600)); // entrada não é alterada
    });
    test('conservação: pago = principal + juros, nunca acima do orçamento, saldo nunca negativo', () {
      for (final m in Method.values) {
        final s = simulate(ds, c(400), m);
        final p = ds.fold(0, (a, d) => a + d.balance);
        expect(s.totalPaid, p + s.interest);
        expect(s.schedule.fold(0, (a, x) => a + x.paid), s.totalPaid);
        expect(s.schedule.every((x) => x.paid <= c(400) && x.balance >= 0), isTrue);
      }
    });
    test('lista vazia', () => expect(simulate([], 0, Method.snow).ok, isTrue));
    test('taxa desconhecida (null) é sinalizada e não vira zero silencioso', () {
      expect(simulate([debt(1, 1000, null, 100)], c(100), Method.snow).assumed, [1]);
      expect(simulate([debt(1, 1000, null, 100)], c(200), Method.snow, unknownRate: 5).interest, greaterThan(0));
      expect(simulate([debt(1, 1000, null, 100)], c(200), Method.snow).interest, 0);
    });
    test('hipótese de taxa muda a ordem da avalanche', () {
      expect(order([debt(1, 500, 3), debt(2, 500, null)], Method.avalanche, 10).map((d) => d.id), [2, 1]);
    });
    test('ajustes mensais: bico de 3 meses e perda de renda', () {
      final a = simulate([debt(1, 1200, 0)], c(100), Method.snow, adjustments: [Adjustment(from: 1, to: 3, amount: c(100))]);
      expect(a.months, 9);
      final b = simulate([debt(1, 1000, 0)], c(100), Method.snow, adjustments: [Adjustment(from: 2, to: 3, amount: -c(100))]);
      expect(b.months, 12);
      expect(b.schedule[1].paid, 0);
    });
    test('ajuste negativo maior que o pagamento limita a zero', () {
      final r = simulate([debt(1, 300, 0)], c(100), Method.snow, adjustments: [Adjustment(from: 1, to: 1, amount: -c(500))]);
      expect(r.schedule.first.paid, 0);
      expect(r.months, 4);
    });
    test('primeiro mês: lista o que pagar em cada dívida', () {
      final r = simulate([debt(1, 1000, 0, 100), debt(2, 200, 0, 50)], c(400), Method.snow);
      expect(r.firstMonth!.payments[2], c(200));
      expect(r.firstMonth!.payments[1], c(200));
      expect(r.firstMonth!.pool, c(400));
    });
    test('dívida fixa (acordo) só recebe a parcela', () {
      final r = simulate([debt(1, 300, 0, 50, false, true), debt(2, 1000, 0, 50)], c(300), Method.snow);
      expect(r.firstMonth!.payments[1], c(50));
      expect(r.firstMonth!.payments[2], c(250));
    });
    test('composição: juros + principal = pago', () {
      for (final x in simulate(ds, c(400), Method.snow).schedule) {
        expect(x.interestPortion + x.principalPortion, x.paid);
      }
    });
    test('diagnóstico: juros maiores que a parcela', () {
      final g = diagnose([debt(1, 1000, 10, 50), debt(2, 1000, 1, 50), debt(3, 1000, null, 50)]);
      expect(g[0].minimumCoversInterest, isFalse);
      expect(g[1].minimumCoversInterest, isTrue);
      expect(g[2].rateKnown, isFalse);
    });
    test('taxa implícita: 12 parcelas de 100 sobre 1000 ≈ 2,92% a.m.', () {
      final r = impliedRate(1000, 100, 12)!;
      expect(r > 2.9 && r < 2.95, isTrue);
      expect(impliedRate(1000, 100, 10), 0);
      expect(impliedRate(0, 10, 3), isNull);
      expect((impliedRate(1000, 1100, 1)! - 10).abs() < 1e-3, isTrue);
    });
    test('mês apertado: essencial primeiro, depois maior taxa, e mostra o que falta', () {
      final a = allocateTight([debt(1, 500, 5, 100), debt(2, 500, 20, 100), debt(3, 500, 1, 100, true)], c(250));
      expect(a.rows.map((r) => r.id), [3, 2, 1]);
      expect(a.rows.map((r) => r.status), ['full', 'full', 'partial']);
      expect(a.shortfall, c(50));
      expect(a.left, 0);
    });
    test('acordo: compara parcelado e à vista com o plano atual', () {
      final d = [debt(1, 1000, 10, 100), debt(2, 500, 0, 50)];
      final r = compareAgreement(d, 1, entry: c(100), parcel: c(60), installments: 10, cash: c(600), budget: c(400), method: Method.snow);
      expect(r.base.ok && r.installment!.ok && r.cash!.ok, isTrue);
      expect(r.installment!.cost, lessThan(r.base.cost));
      expect(r.cash!.cost >= c(600), isTrue);
      expect(r.installment!.months >= 10, isTrue);
    });
    test('acordo sem parcela não inventa resultado', () {
      final r = compareAgreement([debt(1, 1000, 0, 100)], 1, parcel: 0, budget: c(200), method: Method.snow);
      expect(r.installment, isNull);
    });
  });

  group('fixtures do VALIDACAO.md', () {
    test('orçamento: 4200 − 2300 − 250 = 1650; margem 200', () {
      final b = Budget(income: c(4200), expenses: c(2300), reserve: c(250), plan: c(1450));
      expect(b.available, c(1650));
      expect(b.margin, c(200));
    });
    test('dívidas: total 12180; mínimos 950; excedente mensal 500', () {
      final ds = [debt(1, 1240, 12.5, 180), debt(2, 2380, 7.9, 220), debt(3, 6700, 1.8, 350), debt(4, 1860, 9.5, 200)];
      expect(ds.fold(0, (a, d) => a + d.balance), c(12180));
      final mins = ds.fold(0, (a, d) => a + d.minimum);
      expect(mins, c(950));
      expect(c(1450) - mins, c(500));
    });
    test('sem juros: saldo 1000, pagamento 200, quitação em 5 meses', () {
      expect(simulate([debt(1, 1000, 0)], c(200), Method.snow).months, 5);
    });
    test('estratégias divergem em carteira com ordens diferentes', () {
      final ds = [debt(1, 500, 2, 50), debt(2, 3000, 12, 100)];
      expect(order(ds, Method.snow).first.id, 1);
      expect(order(ds, Method.avalanche).first.id, 2);
      expect(simulate(ds, c(500), Method.avalanche).interest, lessThan(simulate(ds, c(500), Method.snow).interest));
    });
    test('plano insuficiente e saldo crescente não geram data', () {
      final r = simulate([debt(1, 10000, 5)], c(100), Method.snow);
      expect(r.ok, isFalse);
    });
    test('vencimento dia 31 em fevereiro, ano bissexto e virada de mês', () {
      expect(dueInMonth(2027, 2, 31), DateTime(2027, 2, 28));
      expect(dueInMonth(2028, 2, 31), DateTime(2028, 2, 29));
      final n = nextDue(31, DateTime(2027, 2, 28, 15));
      expect(n.date, DateTime(2027, 2, 28));
      expect(n.days, 0);
      final m = nextDue(5, DateTime(2026, 12, 20));
      expect(m.date, DateTime(2027, 1, 5));
      expect(m.days, 16);
    });
    test('mês 1 do plano é o mês atual', () {
      expect(endLabel(1, DateTime(2026, 11, 27)), 'nov/2026');
      expect(endLabel(11, DateTime(2026, 11, 27)), 'set/2027');
    });
  });

  group('situação da dívida e dinheiro', () {
    final now = DateTime(2026, 11, 27);
    Debt d(int day) => Debt(id: 1, name: 'X', balance: c(500), minimum: c(100), dueDay: day, createdAt: '2026-11-01');
    test('vencimento passado sem pagamento no mês: atrasada', () => expect(debtStatus(d(10), [], now), DebtStatus.late));
    test('vencimento ainda não chegou: em dia', () => expect(debtStatus(d(28), [], now), DebtStatus.ok));
    test('pagamento registrado no mês cobre a parcela: em dia', () {
      final h = [Movement(id: 1, debtId: 1, debtName: 'X', kind: MoveKind.payment, amount: c(100), date: '2026-11-09', createdAt: '2026-11-09')];
      expect(debtStatus(d(10), h, now), DebtStatus.ok);
    });
    test('pagamento revertido não conta', () {
      final h = [Movement(id: 1, debtId: 1, debtName: 'X', kind: MoveKind.payment, amount: c(100), date: '2026-11-09', reversed: true, createdAt: '2026-11-09')];
      expect(debtStatus(d(10), h, now), DebtStatus.late);
    });
    test('formatação e leitura de valores em reais', () {
      expect(brl(123456), r'R$ 1.234,56');
      expect(parseCents('1.234,56'), 123456);
      expect(parseCents('1234,5'), 123450);
      expect(parseCents(r'R$ 80'), 8000);
      expect(parseCents('12.180'), 1218000);
      expect(parseCents('-5'), isNull);
      expect(parseCents('abc'), isNull);
      expect(pct(12.5), '12,5%');
    });
  });
}
