package br.com.quita.plans;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

public record RateRequest(@NotNull @Positive Long presentValueCents,
    @NotNull @Positive Long paymentCents, @NotNull @Positive Integer installments) { }
