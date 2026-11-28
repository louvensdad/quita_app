package br.com.quita.data;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.LocalDate;
import java.util.List;

/**
 * Cópia para importar, em centavos. importKey identifica cada item na origem (ex.: "local:3" para o app no navegador
 * ou o id da exportação da conta) e impede duplicar dívidas e pagamentos em importações repetidas.
 */
public record ImportRequest(@Valid ImportBudget budget,
    @NotNull @Valid @Size(max = 500) List<ImportDebt> debts,
    @NotNull @Valid @Size(max = 10_000) List<ImportPayment> payments,
    @Valid @Size(max = 50) List<ImportSavingsGoal> savingsGoals,
    @Valid @Size(max = 20_000) List<ImportSavingsMove> savingsMoves) {

    /** Compatível com cópias antigas, que não traziam caixinhas. */
    public ImportRequest(ImportBudget budget, List<ImportDebt> debts, List<ImportPayment> payments) { this(budget, debts, payments, null, null); }
    public List<ImportSavingsGoal> goals() { return savingsGoals == null ? List.of() : savingsGoals; }
    public List<ImportSavingsMove> moves() { return savingsMoves == null ? List.of() : savingsMoves; }

    public record ImportBudget(@NotNull @PositiveOrZero Long incomeCents, @NotNull @PositiveOrZero Long essentialsCents,
        @NotNull @PositiveOrZero Long reserveCents, @Min(1) @Max(31) Integer payDay) { }

    public record ImportDebt(@NotBlank @Size(max = 80) String importKey, @Size(max = 120) String creditor,
        @NotBlank @Size(max = 120) String name, @NotNull @PositiveOrZero @Max(1_000_000_000_000L) Long balanceCents,
        @PositiveOrZero @Max(100) Double monthlyRate, @NotNull @PositiveOrZero @Max(1_000_000_000_000L) Long minimumCents,
        @Min(1) @Max(31) Integer dueDay, boolean essentialRisk, @PastOrPresent LocalDate confirmedAt) { }

    public record ImportPayment(@NotBlank @Size(max = 120) String importKey, @NotBlank @Size(max = 80) String debtImportKey,
        @NotNull @Positive @Max(1_000_000_000_000L) Long amountCents, @NotNull @PastOrPresent LocalDate paidOn) { }

    public record ImportSavingsGoal(@NotBlank @Size(max = 80) String importKey, @NotBlank @Size(max = 60) String name,
        @NotNull @Pattern(regexp = "reserva|objetivo|investimento") String kind, @NotNull @PositiveOrZero @Max(1_000_000_000_000L) Long targetCents) { }

    /** amountCents > 0 guarda, < 0 retira. */
    public record ImportSavingsMove(@NotBlank @Size(max = 120) String importKey, @NotBlank @Size(max = 80) String goalImportKey,
        @NotNull @Min(-1_000_000_000_000L) @Max(1_000_000_000_000L) Long amountCents, @NotNull @PastOrPresent LocalDate movedOn) { }
}
