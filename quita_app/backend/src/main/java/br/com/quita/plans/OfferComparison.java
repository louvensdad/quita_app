package br.com.quita.plans;

public record OfferComparison(Projection base, Projection installment, Projection cash) {
    public record Projection(int months, boolean ok, long costCents, Long entryCents) { }
}
