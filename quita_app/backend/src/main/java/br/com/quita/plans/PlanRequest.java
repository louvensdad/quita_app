package br.com.quita.plans;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.List;

public record PlanRequest(
    @NotNull @Valid List<DebtInput> debts,
    @NotNull @PositiveOrZero Long budgetCents,
    @Pattern(regexp = "snow|avalanche") String method,
    @PositiveOrZero Double unknownRate,
    @PositiveOrZero Long extraCents,
    @PositiveOrZero Long shockCents,
    @Valid @Size(max = 24) List<Adjustment> adjustments
) {
    public PlanRequest(List<DebtInput> debts, Long budgetCents, String method, Double unknownRate, Long extraCents, Long shockCents) {
        this(debts, budgetCents, method, unknownRate, extraCents, shockCents, null);
    }

    /** fixed = acordo: paga só a parcela e nunca recebe excedente. */
    public record DebtInput(@NotNull Long id, @NotBlank @Size(max=120) String name,
        @NotNull @PositiveOrZero Long balanceCents, @PositiveOrZero Double rate,
        @NotNull @PositiveOrZero Long minimumCents, boolean essential, boolean fixed) {
        public DebtInput(Long id, String name, Long balanceCents, Double rate, Long minimumCents, boolean essential) {
            this(id, name, balanceCents, rate, minimumCents, essential, false);
        }
    }

    /** Soma (ou subtrai, se negativo) amountCents ao pagamento nos meses from..to (1 = primeiro mês). */
    public record Adjustment(@NotNull @Min(1) @Max(600) Integer from, @Min(1) @Max(600) Integer to,
        @NotNull Long amountCents) { }
}
