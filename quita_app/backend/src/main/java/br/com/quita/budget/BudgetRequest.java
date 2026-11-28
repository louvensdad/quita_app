package br.com.quita.budget;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;

public record BudgetRequest(@NotNull @PositiveOrZero Long incomeCents,
    @NotNull @PositiveOrZero Long essentialsCents,
    @NotNull @PositiveOrZero Long reserveCents,
    @Min(1) @Max(31) Integer payDay) { }
