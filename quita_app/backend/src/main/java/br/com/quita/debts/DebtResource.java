package br.com.quita.debts;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

public record DebtResource(UUID id, String creditor, String name, long balanceCents,
    Double monthlyRate, long minimumCents, Integer dueDay, boolean essentialRisk,
    String status, String source, long version, Instant updatedAt, LocalDate confirmedAt) { }
