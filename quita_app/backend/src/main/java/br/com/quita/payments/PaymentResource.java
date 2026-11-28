package br.com.quita.payments;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

public record PaymentResource(UUID id, UUID debtId, long amountCents, LocalDate paidOn,
    String source, String status, String idempotencyKey, UUID reversedPaymentId, Instant createdAt) { }
