package br.com.quita.plans;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.List;

/** Comparação de proposta. Nada é enviado ao credor nem aceito. */
public record OfferRequest(
    @NotNull @Valid List<PlanRequest.DebtInput> debts,
    @NotNull Long debtId,
    @NotNull @PositiveOrZero Long budgetCents,
    @Pattern(regexp = "snow|avalanche") String method,
    @PositiveOrZero Double unknownRate,
    @PositiveOrZero Long entryCents,
    @PositiveOrZero Long parcelCents,
    @Min(1) @Max(600) Integer installments,
    @PositiveOrZero Long cashCents
) { }
