package br.com.quita.debts;

import br.com.quita.common.AuditService;
import br.com.quita.common.Preconditions;
import br.com.quita.identity.CurrentUserService;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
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

/**
 * Ajuste de saldo: o usuário informa o saldo que o credor passou. Atualiza a dívida, marca o saldo como conferido hoje
 * e guarda o ajuste no histórico. Não é pagamento e não entra em /payments. Pode ser desfeito enquanto for o ajuste
 * mais recente da dívida e o saldo não tiver mudado depois dele.
 */
@RestController
@RequestMapping("/api/v1")
public class BalanceAdjustmentController {
    private static final String COLUMNS = "id, debt_id, previous_cents, new_cents, adjusted_on, idempotency_key, created_at, source, status, reverses_id, reversed_by_id";
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public BalanceAdjustmentController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    @PostMapping("/debts/{debtId}/balance-adjustments")
    @Transactional
    public ResponseEntity<BalanceAdjustment.Result> adjust(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID debtId,
        @RequestHeader(value = HttpHeaders.IF_MATCH, required = false) String ifMatch,
        @RequestHeader("Idempotency-Key") String key, @RequestBody @jakarta.validation.Valid BalanceAdjustment.Request input) {
        UUID owner = users.resolve(jwt);
        if (key == null || key.isBlank() || key.length() > 128 || key.startsWith("reversal:"))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Idempotency-Key inválida");
        long newCents = input.newBalanceCents();

        // Repetição da mesma chamada (resposta perdida): devolve o ajuste já feito, mesmo que a versão tenha mudado depois dele.
        List<BalanceAdjustment> replay = jdbc.query("SELECT " + COLUMNS + " FROM balance_adjustment WHERE owner_id = ? AND idempotency_key = ?",
            (rs, row) -> map(rs), owner, key);
        if (!replay.isEmpty()) {
            BalanceAdjustment done = replay.getFirst();
            if (!done.debtId().equals(debtId) || done.newCents() != newCents)
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Idempotency-Key já usado com outros dados");
            DebtResource debt = debt(debtId, owner, false);
            return ResponseEntity.ok().header(HttpHeaders.ETAG, Preconditions.etag(debt.version())).body(new BalanceAdjustment.Result(done, debt));
        }

        long expected = Preconditions.requiredVersion(ifMatch);
        DebtResource current = debt(debtId, owner, true);
        if (current.version() != expected)
            throw new ResponseStatusException(HttpStatus.PRECONDITION_FAILED, "A dívida mudou em outra sessão (versão " + current.version() + "). Recarregue antes de ajustar.");
        if (current.balanceCents() == newCents)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "O novo saldo é igual ao cadastrado. Para só registrar que conferiu, use confirmar saldo.");

        jdbc.update("UPDATE debt SET balance_cents = ?, confirmed_at = current_date, version = version + 1, updated_at = now() WHERE id = ? AND owner_id = ?",
            newCents, debtId, owner);
        UUID id = UUID.randomUUID();
        jdbc.update("""
            INSERT INTO balance_adjustment (id, owner_id, debt_id, previous_cents, new_cents, adjusted_on, idempotency_key, source, status, previous_confirmed_at, previous_confirmed_known)
            VALUES (?, ?, ?, ?, ?, current_date, ?, 'MANUAL', 'RECORDED', ?, true)""",
            id, owner, debtId, current.balanceCents(), newCents, key, current.confirmedAt());
        audit.record(owner, "debt.balance_adjust", "debt", debtId);
        return created(id, debtId, owner);
    }

    /** Desfaz um ajuste: volta ao saldo e à confirmação de antes, registrando a reversão ligada ao original. */
    @PostMapping("/balance-adjustments/{id}/reversal")
    @Transactional
    public ResponseEntity<BalanceAdjustment.Result> reverse(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        BalanceAdjustment original = owned(id, owner);
        if ("REVERSAL".equals(original.source())) throw new ResponseStatusException(HttpStatus.CONFLICT, "Reversão de reversão não permitida");
        if (debtOrNull(original.debtId(), owner, true) == null)
            throw new ResponseStatusException(HttpStatus.CONFLICT, "A dívida foi arquivada. O ajuste continua no histórico.");
        original = owned(id, owner); // relido com a dívida travada: outra reversão concorrente já terminou ou espera.
        if (original.reversedById() != null) {
            BalanceAdjustment done = owned(original.reversedById(), owner);
            DebtResource debt = debt(original.debtId(), owner, false);
            return ResponseEntity.ok().header(HttpHeaders.ETAG, Preconditions.etag(debt.version())).body(new BalanceAdjustment.Result(done, debt));
        }
        List<UUID> latest = jdbc.query("""
            SELECT id FROM balance_adjustment WHERE debt_id = ? AND owner_id = ? AND source = 'MANUAL' AND status = 'RECORDED'
            ORDER BY created_at DESC, id DESC LIMIT 1""", (rs, row) -> rs.getObject("id", UUID.class), original.debtId(), owner);
        if (latest.isEmpty() || !latest.getFirst().equals(id))
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Há um ajuste mais recente nesta dívida. Desfaça primeiro o mais recente.");
        DebtResource current = debt(original.debtId(), owner, false);
        if (current.balanceCents() != original.newCents())
            throw new ResponseStatusException(HttpStatus.CONFLICT, "O saldo mudou depois deste ajuste. Corrija o saldo com um novo ajuste.");

        Map<String, Object> before = jdbc.queryForMap("SELECT previous_confirmed_at, previous_confirmed_known FROM balance_adjustment WHERE id = ?", id);
        boolean known = Boolean.TRUE.equals(before.get("previous_confirmed_known"));
        Object restoredConfirmation = known ? before.get("previous_confirmed_at") : current.confirmedAt();
        jdbc.update("UPDATE debt SET balance_cents = ?, confirmed_at = ?, version = version + 1, updated_at = now() WHERE id = ? AND owner_id = ?",
            original.previousCents(), restoredConfirmation, original.debtId(), owner);
        UUID reversalId = UUID.randomUUID();
        jdbc.update("""
            INSERT INTO balance_adjustment (id, owner_id, debt_id, previous_cents, new_cents, adjusted_on, idempotency_key, source, status, reverses_id, previous_confirmed_at, previous_confirmed_known)
            VALUES (?, ?, ?, ?, ?, current_date, ?, 'REVERSAL', 'RECORDED', ?, ?, true)""",
            reversalId, owner, original.debtId(), original.newCents(), original.previousCents(), "reversal:" + id, id, current.confirmedAt());
        jdbc.update("UPDATE balance_adjustment SET status = 'REVERSED', reversed_by_id = ? WHERE id = ? AND owner_id = ?", reversalId, id, owner);
        audit.record(owner, "debt.balance_adjust_reverse", "debt", original.debtId());
        return created(reversalId, original.debtId(), owner);
    }

    @GetMapping("/balance-adjustments")
    public List<BalanceAdjustment> list(@AuthenticationPrincipal Jwt jwt, @RequestParam(defaultValue = "50") int limit) {
        if (limit < 1 || limit > 100) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "limit deve estar entre 1 e 100");
        UUID owner = users.resolve(jwt);
        return jdbc.query("SELECT " + COLUMNS + " FROM balance_adjustment WHERE owner_id = ? ORDER BY created_at DESC, id DESC LIMIT ?",
            (rs, row) -> map(rs), owner, limit);
    }

    private ResponseEntity<BalanceAdjustment.Result> created(UUID adjustmentId, UUID debtId, UUID owner) {
        DebtResource saved = debt(debtId, owner, false);
        return ResponseEntity.status(HttpStatus.CREATED).header(HttpHeaders.ETAG, Preconditions.etag(saved.version()))
            .body(new BalanceAdjustment.Result(owned(adjustmentId, owner), saved));
    }

    private BalanceAdjustment owned(UUID id, UUID owner) {
        List<BalanceAdjustment> rows = jdbc.query("SELECT " + COLUMNS + " FROM balance_adjustment WHERE id = ? AND owner_id = ?", (rs, row) -> map(rs), id, owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return rows.getFirst();
    }

    private DebtResource debt(UUID id, UUID owner, boolean lock) {
        DebtResource found = debtOrNull(id, owner, lock);
        if (found == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return found;
    }

    /** Dívida do dono, não excluída. Com {@code lock}, trava a linha até o fim da transação para o ajuste não correr com outra edição. */
    private DebtResource debtOrNull(UUID id, UUID owner, boolean lock) {
        List<DebtResource> rows = jdbc.query("SELECT " + DebtController.COLUMNS + " FROM debt WHERE id = ? AND owner_id = ? AND status <> 'DELETED'" + (lock ? " FOR UPDATE" : ""),
            (rs, row) -> DebtController.mapDebt(rs), id, owner);
        return rows.isEmpty() ? null : rows.getFirst();
    }

    private static BalanceAdjustment map(ResultSet rs) throws SQLException {
        long previous = rs.getLong("previous_cents"), next = rs.getLong("new_cents");
        return new BalanceAdjustment(rs.getObject("id", UUID.class), rs.getObject("debt_id", UUID.class), previous, next, next - previous,
            rs.getObject("adjusted_on", LocalDate.class), rs.getString("idempotency_key"), rs.getTimestamp("created_at").toInstant(),
            rs.getString("source"), rs.getString("status"), rs.getObject("reverses_id", UUID.class), rs.getObject("reversed_by_id", UUID.class));
    }
}
