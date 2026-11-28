package br.com.quita.debts;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/**
 * Registro de um ajuste de saldo. {@code deltaCents} é novo menos anterior (positivo quando a dívida cresceu).
 * {@code source} REVERSAL marca o ajuste que desfez outro ({@code reversesId}); o original fica com status REVERSED e {@code reversedById}.
 */
public record BalanceAdjustment(UUID id, UUID debtId, long previousCents, long newCents, long deltaCents,
    LocalDate adjustedOn, String idempotencyKey, Instant createdAt,
    String source, String status, UUID reversesId, UUID reversedById) {

    public record Request(@NotNull @PositiveOrZero Long newBalanceCents) { }

    /** Resposta da criação ou reversão: o registro e a dívida já com o saldo resultante e a versão nova. */
    public record Result(BalanceAdjustment adjustment, DebtResource debt) { }
}
