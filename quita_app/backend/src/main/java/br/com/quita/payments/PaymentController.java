package br.com.quita.payments;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1")
public class PaymentController {
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public PaymentController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    @PostMapping("/debts/{debtId}/payments")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public PaymentResource record(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID debtId,
        @RequestHeader("Idempotency-Key") String key, @RequestBody @jakarta.validation.Valid PaymentRequest input) {
        UUID owner = users.resolve(jwt);
        validateKey(key);
        if (!ownedDebt(debtId, owner)) throw new ResponseStatusException(HttpStatus.NOT_FOUND);

        var saved = jdbc.query("""
            INSERT INTO payment (id, owner_id, debt_id, amount_cents, paid_on, source, idempotency_key, status)
            VALUES (?, ?, ?, ?, ?, 'MANUAL', ?, 'RECORDED')
            ON CONFLICT (owner_id, idempotency_key) DO NOTHING
            RETURNING id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            """, (rs, row) -> mapPayment(rs), UUID.randomUUID(), owner, debtId, input.amountCents(), input.paidOn(), key);
        if (!saved.isEmpty()) { audit.record(owner, "payment.record", "payment", saved.getFirst().id()); return saved.getFirst(); }
        PaymentResource existing = findByKey(key, owner);
        if (!existing.debtId().equals(debtId) || existing.amountCents() != input.amountCents() || !existing.paidOn().equals(input.paidOn()))
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Idempotency-Key já usado com outros dados");
        return existing;
    }

    @PostMapping("/payments/{id}/reversal")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public PaymentResource reverse(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        PaymentResource original = findOwned(id, owner);
        if ("REVERSAL".equals(original.source())) throw new ResponseStatusException(HttpStatus.CONFLICT, "Reversão de reversão não permitida");
        String key = "reversal:" + original.id();
        var existingReversal = jdbc.query("""
            SELECT id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            FROM payment WHERE owner_id = ? AND idempotency_key = ?
            """, (rs, row) -> mapPayment(rs), owner, key);
        if (!existingReversal.isEmpty()) return existingReversal.getFirst();

        UUID reversalId = UUID.randomUUID();
        jdbc.update("""
            INSERT INTO payment (id, owner_id, debt_id, amount_cents, paid_on, source, idempotency_key, status, reversed_payment_id)
            VALUES (?, ?, ?, ?, ?, 'REVERSAL', ?, 'REVERSED', ?)
            """, reversalId, owner, original.debtId(), original.amountCents(), LocalDate.now(), key, original.id());
        jdbc.update("UPDATE payment SET status = 'REVERSED', reversed_payment_id = ? WHERE id = ? AND owner_id = ?", reversalId, original.id(), owner);
        audit.record(owner, "payment.reverse", "payment", original.id());
        return findOwned(reversalId, owner);
    }

    @GetMapping("/payments")
    public PaymentPage list(@AuthenticationPrincipal Jwt jwt, @RequestParam(required=false) UUID cursor,
        @RequestParam(defaultValue="50") int limit) {
        if (limit < 1 || limit > 100) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "limit deve estar entre 1 e 100");
        UUID owner = users.resolve(jwt);
        String sql = cursor == null ? """
            SELECT id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            FROM payment WHERE owner_id = ? ORDER BY created_at DESC, id DESC LIMIT ?
            """ : """
            SELECT id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            FROM payment WHERE owner_id = ? AND (created_at, id) <
              (SELECT created_at, id FROM payment WHERE id = ? AND owner_id = ?)
            ORDER BY created_at DESC, id DESC LIMIT ?
            """;
        List<PaymentResource> items = cursor == null
            ? jdbc.query(sql, (rs, row) -> mapPayment(rs), owner, limit + 1)
            : jdbc.query(sql, (rs, row) -> mapPayment(rs), owner, cursor, owner, limit + 1);
        UUID next = items.size() > limit ? items.get(limit - 1).id() : null;
        if (items.size() > limit) items = items.subList(0, limit);
        return new PaymentPage(items, next);
    }

    private boolean ownedDebt(UUID id, UUID owner) {
        Boolean found = jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM debt WHERE id = ? AND owner_id = ? AND status <> 'DELETED')", Boolean.class, id, owner);
        return Boolean.TRUE.equals(found);
    }
    private PaymentResource findByKey(String key, UUID owner) {
        List<PaymentResource> rows = jdbc.query("""
            SELECT id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            FROM payment WHERE owner_id = ? AND idempotency_key = ?
            """, (rs, row) -> mapPayment(rs), owner, key);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR);
        return rows.getFirst();
    }
    private PaymentResource findOwned(UUID id, UUID owner) {
        List<PaymentResource> rows = jdbc.query("""
            SELECT id, debt_id, amount_cents, paid_on, source, status, idempotency_key, reversed_payment_id, created_at
            FROM payment WHERE id = ? AND owner_id = ?
            """, (rs, row) -> mapPayment(rs), id, owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return rows.getFirst();
    }
    private PaymentResource mapPayment(ResultSet rs) throws SQLException {
        UUID reversed = rs.getObject("reversed_payment_id", UUID.class);
        return new PaymentResource(rs.getObject("id", UUID.class), rs.getObject("debt_id", UUID.class),
            rs.getLong("amount_cents"), rs.getObject("paid_on", LocalDate.class), rs.getString("source"),
            rs.getString("status"), rs.getString("idempotency_key"), reversed,
            rs.getTimestamp("created_at").toInstant());
    }
    private void validateKey(String key) {
        if (key == null || key.isBlank() || key.length() > 128)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Idempotency-Key inválida");
    }
}
