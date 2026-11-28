package br.com.quita.budget;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/v1/budget")
public class BudgetController {
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public BudgetController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    @GetMapping
    public ResponseEntity<BudgetResource> get(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        List<BudgetResource> rows = jdbc.query("""
            SELECT id, income_cents, essentials_cents, reserve_cents, pay_day, version, updated_at
            FROM budget WHERE owner_id = ?
            """, (rs, row) -> map(rs), owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Orçamento ainda não cadastrado");
        BudgetResource budget = rows.getFirst();
        return ResponseEntity.ok().header(HttpHeaders.ETAG, etag(budget.version())).body(budget);
    }

    @PutMapping
    @Transactional
    public ResponseEntity<BudgetResource> put(@AuthenticationPrincipal Jwt jwt,
        @RequestHeader(value = HttpHeaders.IF_MATCH, required = false) String ifMatch,
        @RequestHeader(value = HttpHeaders.IF_NONE_MATCH, required = false) String ifNoneMatch,
        @RequestBody @jakarta.validation.Valid BudgetRequest input) {
        Long expectedVersion = BudgetPreconditions.expectedVersion(ifMatch, ifNoneMatch);
        UUID owner = users.resolve(jwt);

        if (expectedVersion != null) {
            int changed = jdbc.update("""
                UPDATE budget SET income_cents = ?, essentials_cents = ?, reserve_cents = ?, pay_day = ?,
                    version = version + 1, updated_at = now()
                WHERE owner_id = ? AND version = ?
                """, input.incomeCents(), input.essentialsCents(), input.reserveCents(), input.payDay(), owner, expectedVersion);
            if (changed == 0) throw new ResponseStatusException(HttpStatus.PRECONDITION_FAILED, "O orçamento mudou. Recarregue antes de salvar.");
        } else {
            int created = jdbc.update("""
                INSERT INTO budget (id, owner_id, income_cents, essentials_cents, reserve_cents, pay_day)
                VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (owner_id) DO NOTHING
                """, UUID.randomUUID(), owner, input.incomeCents(), input.essentialsCents(), input.reserveCents(), input.payDay());
            if (created == 0) throw new ResponseStatusException(HttpStatus.PRECONDITION_FAILED, "Já existe um orçamento. Recarregue antes de salvar.");
        }
        BudgetResource saved = readOwned(owner);
        audit.record(owner, "budget.save", "budget", saved.id());
        return ResponseEntity.ok().header(HttpHeaders.ETAG, etag(saved.version())).body(saved);
    }

    private BudgetResource readOwned(UUID owner) {
        List<BudgetResource> rows = jdbc.query("""
            SELECT id, income_cents, essentials_cents, reserve_cents, pay_day, version, updated_at
            FROM budget WHERE owner_id = ?
            """, (rs, row) -> map(rs), owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR);
        return rows.getFirst();
    }

    private BudgetResource map(ResultSet rs) throws SQLException {
        Number rawDay = (Number) rs.getObject("pay_day");
        return new BudgetResource(rs.getObject("id", UUID.class), rs.getLong("income_cents"),
            rs.getLong("essentials_cents"), rs.getLong("reserve_cents"), rawDay == null ? null : rawDay.intValue(),
            rs.getLong("version"), rs.getTimestamp("updated_at").toInstant());
    }

    private String etag(long version) { return "\"" + version + "\""; }
}
