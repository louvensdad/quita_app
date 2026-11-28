package br.com.quita.debts;

import jakarta.validation.constraints.*;

public record DebtRequest(@NotBlank @Size(max=120) String creditor,
    @NotBlank @Size(max=120) String name,
    @NotNull @PositiveOrZero Long balanceCents,
    @PositiveOrZero Double monthlyRate,
    @NotNull @PositiveOrZero Long minimumCents,
    @Min(1) @Max(31) Integer dueDay,
    boolean essentialRisk) { }
