package br.com.quita.plans;

import static org.junit.jupiter.api.Assertions.*;
import java.util.List;
import org.junit.jupiter.api.Test;

class PlanEngineTest {
    private final PlanEngine engine = new PlanEngine();

    private PlanRequest.DebtInput debt(long id, String name, long balance, Double rate, long minimum, boolean essential) {
        return new PlanRequest.DebtInput(id, name, balance, rate, minimum, essential);
    }

    @Test
    void exactPaymentClosesDebtWithoutNegativeBalance() {
        var result = engine.simulate(new PlanRequest(List.of(debt(1, "Conta", 10_000, 0d, 10_000, false)), 10_000L, "snow", null, null, null));
        assertTrue(result.ok());
        assertEquals(1, result.months());
        assertEquals(0, result.interestCents());
        assertEquals(10_000, result.totalPaidCents());
    }

    @Test
    void interestEqualToPaymentDoesNotReduceBalanceAndStopsAtHorizon() {
        var result = engine.simulate(new PlanRequest(List.of(debt(1, "Cartão", 10_000, 1d, 100, false)), 100L, "avalanche", null, null, null));
        assertFalse(result.ok());
        assertEquals(600, result.months());
    }

    @Test
    void unknownRateRemainsAssumedAndExplicitHypothesisChangesInterest() {
        var base = List.of(debt(1, "Empréstimo", 10_000, null, 20_000, false));
        var optimistic = engine.simulate(new PlanRequest(base, 11_000L, "snow", null, null, null));
        var hypothetical = engine.simulate(new PlanRequest(base, 11_000L, "snow", 5d, null, null));
        assertEquals(List.of(1L), optimistic.assumed());
        assertEquals(0, optimistic.interestCents());
        assertEquals(500, hypothetical.interestCents());
    }

    @Test
    void immediateExtraPaysBeforeInterest() {
        var result = engine.simulate(new PlanRequest(List.of(debt(1, "Conta", 5_000, 10d, 500, false)), 1_000L, "snow", null, 5_000L, null));
        assertTrue(result.ok());
        assertEquals(0, result.months());
        assertEquals(5_000, result.totalPaidCents());
        assertEquals(0, result.interestCents());
    }

    @Test
    void tightBudgetProtectsEssentialDebtFirst() {
        var result = engine.allocateTight(List.of(debt(1, "Cartão", 50_000, 9d, 4_000, false), debt(2, "Luz", 20_000, null, 3_000, true)), 3_000, null);
        assertEquals(2, result.rows().getFirst().id());
        assertEquals(3_000, result.rows().getFirst().giveCents());
        assertEquals(0, result.rows().getLast().giveCents());
    }

    @Test
    void impliedRateHasZeroRateWhenOfferTotalDoesNotExceedCashPrice() {
        assertEquals(0d, engine.impliedRate(12_000, 1_000, 12).doubleValue());
        assertTrue(engine.impliedRate(10_000, 1_200, 10) > 0);
        assertNull(engine.impliedRate(0, 100, 10));
    }
}
