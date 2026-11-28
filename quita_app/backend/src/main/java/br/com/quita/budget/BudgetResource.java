package br.com.quita.budget;

import java.time.Instant;
import java.util.UUID;

public record BudgetResource(UUID id, long incomeCents, long essentialsCents,
    long reserveCents, Integer payDay, long version, Instant updatedAt) { }
