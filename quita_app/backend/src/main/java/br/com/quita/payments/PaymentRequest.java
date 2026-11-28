package br.com.quita.payments;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.time.LocalDate;

public record PaymentRequest(@NotNull @Positive Long amountCents, @NotNull LocalDate paidOn) { }
