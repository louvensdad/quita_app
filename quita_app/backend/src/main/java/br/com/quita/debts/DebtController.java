package br.com.quita.debts;

import br.com.quita.common.AuditService;
import br.com.quita.common.Preconditions;
import br.com.quita.identity.CurrentUserService;
import org.springframework.http.HttpHeaders;
import org.springframework.http.ResponseEntity;
import java.math.BigDecimal;
import java.sql.ResultSet;
import java.sql.SQLException;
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
@RequestMapping("/api/v1/debts")
public class DebtController {
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public DebtController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }
    static final String COLUMNS = """
        id, creditor, name, balance_cents, monthly_rate, minimum_cents, due_day,
        essential_risk, status, source, version, updated_at, confirmed_at
        """;

    @GetMapping
    public List<DebtResource> list(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        return jdbc.query("SELECT " + COLUMNS + " FROM debt WHERE owner_id = ? AND status <> 'DELETED' ORDER BY created_at, id", (rs, row) -> mapDebt(rs), owner);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public DebtResource create(@AuthenticationPrincipal Jwt jwt, @RequestBody @jakarta.validation.Valid DebtRequest request) {
        UUID owner = users.resolve(jwt), id = UUID.randomUUID();
        jdbc.update("""
            INSERT INTO debt (id, owner_id, creditor, name, balance_cents, monthly_rate, minimum_cents, due_day, essential_risk)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, owner, request.creditor().trim(), request.name().trim(), request.balanceCents(),
            request.monthlyRate() == null ? null : BigDecimal.valueOf(request.monthlyRate()),
            request.minimumCents(), request.dueDay(), request.essentialRisk());
        audit.record(owner, "debt.create", "debt", id);
        return findOwned(id, owner);
    }

    @GetMapping("/{id}")
    public ResponseEntity<DebtResource> get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        DebtResource debt = findOwned(id, users.resolve(jwt));
        return ResponseEntity.ok().header(HttpHeaders.ETAG, Preconditions.etag(debt.version())).body(debt);
    }

    /** Corrige o cadastro. Corpo com a representação completa; exige If-Match com a versão lida. */
    @PatchMapping("/{id}")
    @Transactional
    public ResponseEntity<DebtResource> update(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
        @RequestHeader(value = HttpHeaders.IF_MATCH, required = false) String ifMatch,
        @RequestBody @jakarta.validation.Valid DebtRequest request) {
        long expected = Preconditions.requiredVersion(ifMatch);
        UUID owner = users.resolve(jwt);
        DebtResource current = findOwned(id, owner);
        int changed = jdbc.update("""
            UPDATE debt SET creditor = ?, name = ?, balance_cents = ?, monthly_rate = ?, minimum_cents = ?, due_day = ?,
                essential_risk = ?, version = version + 1, updated_at = now()
            WHERE id = ? AND owner_id = ? AND version = ? AND status <> 'DELETED'
            """, request.creditor().trim(), request.name().trim(), request.balanceCents(),
            request.monthlyRate() == null ? null : BigDecimal.valueOf(request.monthlyRate()),
            request.minimumCents(), request.dueDay(), request.essentialRisk(), id, owner, expected);
        if (changed == 0) throw new ResponseStatusException(HttpStatus.PRECONDITION_FAILED,
            "A dívida mudou em outra sessão (versão " + current.version() + "). Recarregue antes de salvar.");
        audit.record(owner, "debt.update", "debt", id);
        DebtResource saved = findOwned(id, owner);
        return ResponseEntity.ok().header(HttpHeaders.ETAG, Preconditions.etag(saved.version())).body(saved);
    }

    /** O usuário declara que conferiu o saldo com o credor hoje. Não é confirmação do credor. */
    @PostMapping("/{id}/confirm-balance")
    @Transactional
    public DebtResource confirmBalance(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        int changed = jdbc.update("UPDATE debt SET confirmed_at = current_date, version = version + 1, updated_at = now() WHERE id = ? AND owner_id = ? AND status <> 'DELETED'", id, owner);
        if (changed == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        audit.record(owner, "debt.confirm_balance", "debt", id);
        return findOwned(id, owner);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void delete(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        int changed = jdbc.update("UPDATE debt SET status = 'DELETED', version = version + 1, updated_at = now() WHERE id = ? AND owner_id = ? AND status <> 'DELETED'", id, owner);
        if (changed == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        audit.record(owner, "debt.archive", "debt", id);
    }

    private DebtResource findOwned(UUID id, UUID owner) {
        List<DebtResource> rows = jdbc.query("SELECT " + COLUMNS + " FROM debt WHERE id = ? AND owner_id = ? AND status <> 'DELETED'", (rs, row) -> mapDebt(rs), id, owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return rows.getFirst();
    }

    static DebtResource mapDebt(ResultSet rs) throws SQLException {
        BigDecimal rate = rs.getBigDecimal("monthly_rate");
        Number dueDayValue = (Number) rs.getObject("due_day");
        Integer dueDay = dueDayValue == null ? null : dueDayValue.intValue();
        return new DebtResource(rs.getObject("id", UUID.class), rs.getString("creditor"), rs.getString("name"),
            rs.getLong("balance_cents"), rate == null ? null : rate.doubleValue(), rs.getLong("minimum_cents"),
            dueDay, rs.getBoolean("essential_risk"), rs.getString("status"), rs.getString("source"),
            rs.getLong("version"), rs.getTimestamp("updated_at").toInstant(), rs.getObject("confirmed_at", java.time.LocalDate.class));
    }
}
