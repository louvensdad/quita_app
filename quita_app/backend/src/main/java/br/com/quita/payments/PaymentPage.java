package br.com.quita.payments;

import java.util.List;
import java.util.UUID;

public record PaymentPage(List<PaymentResource> items, UUID nextCursor) { }
