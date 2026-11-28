package br.com.quita.plans;

import java.util.*;
import org.springframework.stereotype.Service;

/**
 * Motor determinístico em centavos inteiros, porte fiel de app-v3/dist/js/engine.js (v3.0.0).
 * Não inclui multas, seguros, impostos, CET nem regras diárias de contrato.
 */
@Service
public class PlanEngine {
    public static final int HORIZON = 600;
    public static final String VERSION = "3.0.0";
    private static final long OVERFLOW_GUARD = 100_000_000_000_000L;

    private static final class Debt {
        final long id; final String name; final long minimum; final double rate; final boolean known;
        final boolean essential; final boolean fixed;
        long balance;
        Debt(PlanRequest.DebtInput d, double hypothesis) {
            id = d.id(); name = d.name(); minimum = d.minimumCents(); balance = d.balanceCents();
            known = d.rate() != null; rate = known ? d.rate() : hypothesis;
            essential = d.essential(); fixed = d.fixed();
        }
    }

    private static double hypothesis(Double unknownRate) {
        return unknownRate == null || !Double.isFinite(unknownRate) ? 0 : Math.max(0, unknownRate);
    }

    /** Ordem: risco essencial vence; depois a estratégia; depois o id (desempate estável). */
    static Comparator<Debt> order(String method) {
        Comparator<Debt> c = Comparator.comparing((Debt d) -> !d.essential);
        c = "avalanche".equals(method)
            ? c.thenComparing(Comparator.comparingDouble((Debt d) -> d.rate).reversed())
            : c.thenComparingLong(d -> d.balance);
        return c.thenComparingLong(d -> d.id);
    }

    /** Ids na ordem de prioridade (sem dívidas fixas). */
    public List<Long> order(List<PlanRequest.DebtInput> raw, String method, Double unknownRate) {
        double h = hypothesis(unknownRate);
        return raw.stream().filter(d -> d.balanceCents() > 0).map(d -> new Debt(d, h))
            .sorted(order(method)).map(d -> d.id).toList();
    }

    public PlanResponse simulate(PlanRequest in) {
        double h = hypothesis(in.unknownRate());
        String method = in.method() == null ? "snow" : in.method();
        List<Debt> fixed = new ArrayList<>(), flexible = new ArrayList<>();
        for (var raw : in.debts()) if (raw.balanceCents() > 0) (raw.fixed() ? fixed : flexible).add(new Debt(raw, h));
        flexible.sort(order(method));
        List<Debt> debts = new ArrayList<>(fixed);
        debts.addAll(flexible);
        List<Long> assumed = debts.stream().filter(d -> !d.known).map(d -> d.id).toList();
        List<PlanResponse.Event> events = new ArrayList<>();
        List<PlanResponse.MonthRow> schedule = new ArrayList<>();
        List<Long> points = new ArrayList<>();
        PlanResponse.FirstMonth firstMonth = null;
        List<PlanRequest.Adjustment> adjustments = in.adjustments() == null ? List.of() : in.adjustments();
        long budget = Math.max(0, nz(in.budgetCents()));
        long shock = Math.max(0, nz(in.shockCents()));
        long extra = Math.max(0, nz(in.extraCents()));
        long totalPaid = 0, totalInterest = 0;

        if (extra > 0) {
            for (Debt d : debts) {
                if (d.fixed) continue;
                long p = Math.min(d.balance, extra);
                d.balance -= p; extra -= p; totalPaid += p;
                if (d.balance <= 0) events.add(new PlanResponse.Event(d.id, d.name, 0));
            }
            debts.removeIf(d -> d.balance <= 0);
        }
        points.add(sum(debts));
        int months = 0;
        while (!debts.isEmpty() && months < HORIZON) {
            months++;
            long delta = months == 1 ? -shock : 0;
            for (var a : adjustments) {
                int from = Math.max(1, a.from()), to = Math.max(from, a.to() == null ? from : a.to());
                if (months >= from && months <= to) delta += a.amountCents();
            }
            long poolStart = Math.max(0, budget + delta), pool = poolStart, accrued = 0, paid = 0;
            Map<Long, Long> pays = months == 1 ? new LinkedHashMap<>() : null;
            for (Debt d : debts) { long i = Math.round(d.balance * d.rate / 100.0); d.balance += i; accrued += i; }
            for (Debt d : debts) {
                long p = Math.min(Math.min(d.balance, d.minimum), pool);
                d.balance -= p; pool -= p; paid += p;
                if (pays != null) pays.merge(d.id, p, Long::sum);
            }
            for (Debt d : debts) {
                if (d.fixed) continue;
                long p = Math.min(d.balance, pool);
                d.balance -= p; pool -= p; paid += p;
                if (pays != null) pays.merge(d.id, p, Long::sum);
            }
            if (pays != null) {
                firstMonth = new PlanResponse.FirstMonth(poolStart, debts.stream()
                    .map(d -> new PlanResponse.Payment(d.id, d.name, pays.getOrDefault(d.id, 0L))).toList());
            }
            for (Debt d : debts) if (d.balance <= 0) events.add(new PlanResponse.Event(d.id, d.name, months));
            debts.removeIf(d -> d.balance <= 0);
            long remaining = sum(debts);
            totalInterest = Math.addExact(totalInterest, accrued);
            totalPaid = Math.addExact(totalPaid, paid);
            long interestPortion = Math.min(paid, accrued);
            schedule.add(new PlanResponse.MonthRow(months, paid, accrued, interestPortion, paid - interestPortion, remaining));
            points.add(remaining);
            if (remaining > OVERFLOW_GUARD) break;
        }
        return new PlanResponse(months, totalInterest, totalPaid, debts.isEmpty(), assumed, VERSION, HORIZON,
            events, points, schedule, firstMonth);
    }

    /** Diagnóstico por dívida: juros do mês contra a parcela cadastrada. */
    public List<DiagnosisRow> diagnose(List<PlanRequest.DebtInput> raw, Double unknownRate) {
        double h = hypothesis(unknownRate);
        return raw.stream().filter(d -> d.balanceCents() > 0).map(d -> {
            Debt x = new Debt(d, h);
            long interest = Math.round(x.balance * x.rate / 100.0);
            return new DiagnosisRow(x.id, interest, x.known, x.minimum > interest);
        }).toList();
    }

    public AllocationResponse allocateTight(List<PlanRequest.DebtInput> raw, long availableCents, Double unknownRate) {
        double h = hypothesis(unknownRate);
        List<Debt> debts = raw.stream().filter(d -> d.balanceCents() > 0)
            .map(d -> new Debt(d, h))
            .sorted(Comparator.comparing((Debt d) -> !d.essential)
                .thenComparing(Comparator.comparingDouble((Debt d) -> d.rate).reversed())
                .thenComparingLong(d -> d.id)).toList();
        long left = Math.max(0, availableCents), totalNeed = 0;
        List<AllocationResponse.Row> rows = new ArrayList<>();
        for (Debt d : debts) {
            long need = Math.min(d.minimum, d.balance);
            long give = Math.min(need, left);
            left -= give;
            totalNeed = Math.addExact(totalNeed, need);
            String status = give >= need ? "full" : give > 0 ? "partial" : "none";
            rows.add(new AllocationResponse.Row(d.id, d.name, d.essential, need, give, status));
        }
        return new AllocationResponse(rows, left, totalNeed, Math.max(0, totalNeed - Math.max(0, availableCents)));
    }

    /** Compara o plano atual com um acordo parcelado e/ou à vista para uma dívida. */
    public OfferComparison compareAgreement(OfferRequest in) {
        var base = simulate(new PlanRequest(in.debts(), in.budgetCents(), in.method(), in.unknownRate(), null, null));
        var target = in.debts().stream().filter(d -> d.id().equals(in.debtId())).findFirst().orElse(null);
        var rest = in.debts().stream().filter(d -> !d.id().equals(in.debtId())).toList();
        long parcel = nz(in.parcelCents()), entry = nz(in.entryCents()), cash = nz(in.cashCents());
        int n = in.installments() == null ? 0 : in.installments();
        OfferComparison.Projection installment = null, cashProjection = null;
        if (target != null && parcel > 0 && n >= 1) {
            List<PlanRequest.DebtInput> withAgreement = new ArrayList<>(rest);
            withAgreement.add(new PlanRequest.DebtInput(-1L, "Acordo", Math.multiplyExact(parcel, n), 0d, parcel, target.essential(), true));
            var sim = simulate(new PlanRequest(withAgreement, in.budgetCents(), in.method(), in.unknownRate(), null, null));
            installment = new OfferComparison.Projection(sim.months(), sim.ok(), sim.totalPaidCents() + entry, entry);
        }
        if (target != null && cash > 0) {
            var sim = simulate(new PlanRequest(rest, in.budgetCents(), in.method(), in.unknownRate(), null, null));
            cashProjection = new OfferComparison.Projection(sim.months(), sim.ok(), sim.totalPaidCents() + cash, cash);
        }
        return new OfferComparison(new OfferComparison.Projection(base.months(), base.ok(), base.totalPaidCents(), null),
            installment, cashProjection);
    }

    /** Taxa mensal nominal em percentual; null quando o fluxo não tem solução finita. */
    public Double impliedRate(long presentValueCents, long paymentCents, int installments) {
        if (presentValueCents <= 0 || paymentCents <= 0 || installments < 1) return null;
        if (paymentCents * (double) installments <= presentValueCents) return 0d;
        double lo = 0, hi = 0.01;
        while (annuityDifference(presentValueCents, paymentCents, installments, hi) > 0 && hi < 10) hi *= 2;
        if (annuityDifference(presentValueCents, paymentCents, installments, hi) > 0) return null;
        for (int i = 0; i < 100; i++) {
            double mid = (lo + hi) / 2;
            if (annuityDifference(presentValueCents, paymentCents, installments, mid) > 0) lo = mid;
            else hi = mid;
        }
        return Math.round(((lo + hi) / 2) * 100 * 10_000) / 10_000d;
    }

    private double annuityDifference(long pv, long payment, int n, double monthlyRate) {
        return monthlyRate == 0 ? (double) payment * n - pv
            : payment * (1 - Math.pow(1 + monthlyRate, -n)) / monthlyRate - pv;
    }

    private static long nz(Long v) { return v == null ? 0 : v; }
    private static long sum(List<Debt> debts) { return debts.stream().mapToLong(d -> d.balance).sum(); }
}
