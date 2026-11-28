package br.com.quita.plans;

import static org.junit.jupiter.api.Assertions.*;

import java.util.*;
import java.util.stream.Collectors;
import org.junit.jupiter.api.Test;

/**
 * Os 22 cenários de app-v3/tests/engine.test.cjs, em centavos inteiros.
 * Cada teste traz o nome do cenário de referência.
 */
class PlanEngineParityTest {
    private final PlanEngine e = new PlanEngine();

    private static PlanRequest.DebtInput d(long id, long balance, Double rate, long minimum, boolean essential, boolean fixed) {
        return new PlanRequest.DebtInput(id, "Dívida " + id, balance, rate, minimum, essential, fixed);
    }
    private static PlanRequest.DebtInput d(long id, long balance, Double rate, long minimum) { return d(id, balance, rate, minimum, false, false); }
    private static PlanRequest.DebtInput d(long id, long balance, Double rate) { return d(id, balance, rate, 0); }
    private PlanResponse sim(List<PlanRequest.DebtInput> ds, long budget, String m, Double hyp, Long extra, Long shock, List<PlanRequest.Adjustment> adj) {
        return e.simulate(new PlanRequest(ds, budget, m, hyp, extra, shock, adj));
    }
    private PlanResponse sim(List<PlanRequest.DebtInput> ds, long budget) { return sim(ds, budget, "snow", null, null, null, null); }
    private static Map<Long, Long> firstMonth(PlanResponse r) {
        return r.firstMonth().payments().stream().collect(Collectors.toMap(PlanResponse.Payment::id, PlanResponse.Payment::amountCents));
    }
    private static final List<PlanRequest.DebtInput> DS = List.of(d(1, 60_000, 1d, 3_000), d(2, 200_000, 15d, 10_000));

    @Test void zeroJurosEPagamentoExato() {
        var r = sim(List.of(d(1, 100_000, 0d)), 10_000);
        assertEquals(10, r.months()); assertEquals(0, r.interestCents()); assertTrue(r.ok());
        assertEquals(100_000, r.schedule().stream().mapToLong(PlanResponse.MonthRow::paidCents).sum());
    }
    @Test void jurosIguaisAoPagamentoSemAmortizacao() {
        var r = sim(List.of(d(1, 100_000, 10d)), 10_000);
        assertFalse(r.ok()); assertEquals(600, r.months());
    }
    @Test void pagamentoAcimaDoSaldoNaoCriaSaldoNegativo() {
        var r = sim(List.of(d(1, 100_000, 10d)), 110_000);
        assertEquals(1, r.months()); assertEquals(10_000, r.interestCents());
    }
    @Test void extraImediato() {
        var r = sim(List.of(d(1, 100_000, 0d)), 10_000, "snow", null, 50_000L, null, null);
        assertEquals(5, r.months()); assertEquals(50_000, r.pointsCents().getFirst());
    }
    @Test void imprevistoLimitadoAZeroNoPrimeiroMes() {
        var r = sim(List.of(d(1, 100_000, 0d)), 10_000, "snow", null, null, 30_000L, null);
        assertEquals(11, r.months()); assertEquals(0, r.schedule().getFirst().paidCents());
    }
    @Test void extraQuitaTudoNaHora() {
        var r = sim(List.of(d(1, 100_000, 10d)), 10_000, "snow", null, 200_000L, null, null);
        assertEquals(0, r.months()); assertEquals(0, r.interestCents()); assertTrue(r.ok());
    }
    @Test void essencialPrevaleceNaOrdem() {
        assertEquals(List.of(2L, 1L), e.order(List.of(d(1, 10_000, 10d), d(2, 50_000, 1d, 0, true, false)), "avalanche", null));
    }
    @Test void avalancheCustaMenosJurosENaoAlteraAEntrada() {
        var snapshot = List.copyOf(DS);
        var s = sim(DS, 40_000, "snow", null, null, null, null);
        var a = sim(DS, 40_000, "avalanche", null, null, null, null);
        assertTrue(a.interestCents() < s.interestCents());
        assertEquals(snapshot, DS);
    }
    @Test void conservacaoPagoIgualPrincipalMaisJuros() {
        long principal = DS.stream().mapToLong(PlanRequest.DebtInput::balanceCents).sum();
        for (String m : List.of("snow", "avalanche")) {
            var s = sim(DS, 40_000, m, null, null, null, null);
            assertEquals(principal + s.interestCents(), s.totalPaidCents());
            assertEquals(s.totalPaidCents(), s.schedule().stream().mapToLong(PlanResponse.MonthRow::paidCents).sum());
            assertTrue(s.schedule().stream().allMatch(x -> x.paidCents() <= 40_000 && x.balanceCents() >= 0));
        }
    }
    @Test void listaVazia() { assertTrue(sim(List.of(), 0).ok()); }
    @Test void taxaDesconhecidaESinalizadaENaoViraZeroSilencioso() {
        assertEquals(List.of(1L), sim(List.of(d(1, 100_000, null, 10_000)), 10_000).assumed());
        assertTrue(sim(List.of(d(1, 100_000, null, 10_000)), 20_000, "snow", 5d, null, null, null).interestCents() > 0);
        assertEquals(0, sim(List.of(d(1, 100_000, null, 10_000)), 20_000).interestCents());
    }
    @Test void hipoteseDeTaxaMudaAOrdemDaAvalanche() {
        assertEquals(List.of(2L, 1L), e.order(List.of(d(1, 50_000, 3d), d(2, 50_000, null)), "avalanche", 10d));
    }
    @Test void ajustesMensaisBicoEPerdaDeRenda() {
        var a = sim(List.of(d(1, 120_000, 0d)), 10_000, "snow", null, null, null, List.of(new PlanRequest.Adjustment(1, 3, 10_000L)));
        assertEquals(9, a.months());
        var b = sim(List.of(d(1, 100_000, 0d)), 10_000, "snow", null, null, null, List.of(new PlanRequest.Adjustment(2, 3, -10_000L)));
        assertEquals(12, b.months()); assertEquals(0, b.schedule().get(1).paidCents());
    }
    @Test void ajusteNegativoMaiorQueOPagamentoLimitaAZero() {
        var r = sim(List.of(d(1, 30_000, 0d)), 10_000, "snow", null, null, null, List.of(new PlanRequest.Adjustment(1, 1, -50_000L)));
        assertEquals(0, r.schedule().getFirst().paidCents()); assertEquals(4, r.months());
    }
    @Test void primeiroMesListaOQuePagarEmCadaDivida() {
        var r = sim(List.of(d(1, 100_000, 0d, 10_000), d(2, 20_000, 0d, 5_000)), 40_000);
        var m = firstMonth(r);
        assertEquals(20_000, m.get(2L)); assertEquals(20_000, m.get(1L)); assertEquals(40_000, r.firstMonth().poolCents());
    }
    @Test void dividaFixaSoRecebeAParcela() {
        var r = sim(List.of(d(1, 30_000, 0d, 5_000, false, true), d(2, 100_000, 0d, 5_000)), 30_000);
        var m = firstMonth(r);
        assertEquals(5_000, m.get(1L)); assertEquals(25_000, m.get(2L));
    }
    @Test void composicaoJurosMaisPrincipalIgualPago() {
        for (var x : sim(DS, 40_000).schedule()) assertEquals(x.paidCents(), x.interestPortionCents() + x.principalPortionCents());
    }
    @Test void diagnosticoJurosMaioresQueAParcela() {
        var g = e.diagnose(List.of(d(1, 100_000, 10d, 5_000), d(2, 100_000, 1d, 5_000), d(3, 100_000, null, 5_000)), null);
        assertFalse(g.get(0).minimumCoversInterest()); assertTrue(g.get(1).minimumCoversInterest()); assertFalse(g.get(2).rateKnown());
    }
    @Test void taxaImplicita() {
        double r = e.impliedRate(100_000, 10_000, 12);
        assertTrue(r > 2.9 && r < 2.95, String.valueOf(r));
        assertEquals(0d, e.impliedRate(100_000, 10_000, 10));
        assertNull(e.impliedRate(0, 1_000, 3));
        assertEquals(10d, e.impliedRate(100_000, 110_000, 1), 1e-3);
    }
    @Test void mesApertadoEssencialPrimeiroDepoisMaiorTaxa() {
        var a = e.allocateTight(List.of(d(1, 50_000, 5d, 10_000), d(2, 50_000, 20d, 10_000), d(3, 50_000, 1d, 10_000, true, false)), 25_000, null);
        assertEquals(List.of(3L, 2L, 1L), a.rows().stream().map(AllocationResponse.Row::id).toList());
        assertEquals(List.of("full", "full", "partial"), a.rows().stream().map(AllocationResponse.Row::status).toList());
        assertEquals(5_000, a.shortfallCents()); assertEquals(0, a.leftCents());
    }
    @Test void acordoComparaParceladoEAVistaComOPlanoAtual() {
        var c = e.compareAgreement(new OfferRequest(List.of(d(1, 100_000, 10d, 10_000), d(2, 50_000, 0d, 5_000)), 1L, 40_000L, "snow", null, 10_000L, 6_000L, 10, 60_000L));
        assertTrue(c.base().ok() && c.installment().ok() && c.cash().ok());
        assertTrue(c.installment().costCents() < c.base().costCents());
        assertTrue(c.cash().costCents() >= 60_000);
        assertTrue(c.installment().months() >= 10);
    }
    @Test void acordoSemParcelaNaoInventaResultado() {
        var c = e.compareAgreement(new OfferRequest(List.of(d(1, 100_000, 0d, 10_000)), 1L, 20_000L, "snow", null, 0L, 0L, 1, null));
        assertNull(c.installment());
    }
}
