package br.com.quita.plans;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import java.util.List;

public record AllocationRequest(@NotNull @Valid List<PlanRequest.DebtInput> debts,
    @NotNull @PositiveOrZero Long availableCents, @PositiveOrZero Double unknownRate) { }
