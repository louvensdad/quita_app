package br.com.quita.plans;

import java.util.List;

/** Projeção determinística. Todos os valores monetários em centavos inteiros. */
public record PlanResponse(int months, long interestCents, long totalPaidCents, boolean ok,
    List<Long> assumed, String engine, int horizon,
    List<Event> events, List<Long> pointsCents, List<MonthRow> schedule, FirstMonth firstMonth) {

    public record Event(long id, String name, int month) { }
    public record MonthRow(int month, long paidCents, long interestCents, long interestPortionCents,
        long principalPortionCents, long balanceCents) { }
    public record FirstMonth(long poolCents, List<Payment> payments) { }
    public record Payment(long id, String name, long amountCents) { }
}
