package br.com.quita.savings;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.math.BigDecimal;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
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

/**
 * Guardar e investir: caixinhas, movimentos manuais e plano de aporte. O dono vem sempre do JWT.
 * Registros não movimentam dinheiro. Retiradas (e desfazer um guardado) nunca deixam uma caixinha negativa.
 */
@RestController
@RequestMapping("/api/v1/savings")
public class SavingsController {
    public static final int MAX_GOALS = 50;
    static final int MAX_MOVES = 20_000;
    static final long MAX_CENTS = 1_000_000_000_000L;
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;

    public SavingsController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    public record GoalRequest(@NotBlank @Size(max = 60) String name, @NotNull @Pattern(regexp = "reserva|objetivo|investimento") String kind,
        @NotNull @PositiveOrZero @Max(MAX_CENTS) Long targetCents) { }
    public record GoalResource(UUID id, String name, String kind, long targetCents, long savedCents, Instant createdAt) { }
    public record MoveRequest(@NotNull @Min(-MAX_CENTS) @Max(MAX_CENTS) Long amountCents, @NotNull @PastOrPresent LocalDate movedOn) { }
    public record MoveResource(UUID id, UUID goalId, long amountCents, LocalDate movedOn, Instant createdAt) { }
    public record PlanRequest(@NotNull @PositiveOrZero @Max(MAX_CENTS) Long monthlyCents,
        @NotNull @DecimalMin("0") @DecimalMax("20") Double monthlyRate, @NotNull @Min(1) @Max(600) Integer months) { }
    public record PlanResource(long monthlyCents, double monthlyRate, int months, Instant updatedAt) { }
    public record SavingsView(List<GoalResource> goals, List<MoveResource> moves, PlanResource plan, long totalCents) { }

    @GetMapping
    public SavingsView view(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        List<GoalResource> goals = goals(owner);
        List<MoveResource> moves = jdbc.query("SELECT id, goal_id, amount_cents, moved_on, created_at FROM savings_move WHERE owner_id = ? ORDER BY moved_on DESC, created_at DESC, id",
            (rs, r) -> mapMove(rs), owner);
        return new SavingsView(goals, moves, plan(owner), goals.stream().mapToLong(GoalResource::savedCents).sum());
    }

    @PostMapping("/goals")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public GoalResource createGoal(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody GoalRequest in) {
        UUID owner = users.resolve(jwt);
        jdbc.queryForObject("SELECT id FROM app_user WHERE id = ? FOR UPDATE", UUID.class, owner); // serializa o limite por usuário
        Integer count = jdbc.queryForObject("SELECT count(*) FROM savings_goal WHERE owner_id = ?", Integer.class, owner);
        if (count != null && count >= MAX_GOALS) throw new ResponseStatusException(HttpStatus.CONFLICT, "Limite de " + MAX_GOALS + " caixinhas.");
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO savings_goal (id, owner_id, name, kind, target_cents) VALUES (?, ?, ?, ?, ?)", id, owner, in.name().trim(), in.kind(), in.targetCents());
        audit.record(owner, "savings.goal.create", "savings_goal", id);
        return goal(owner, id);
    }

    @DeleteMapping("/goals/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void deleteGoal(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        jdbc.update("DELETE FROM savings_move WHERE goal_id = ? AND owner_id = ?", id, owner);
        if (jdbc.update("DELETE FROM savings_goal WHERE id = ? AND owner_id = ?", id, owner) == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        audit.record(owner, "savings.goal.delete", "savings_goal", id);
    }

    /** Guardar (amountCents > 0) ou retirar (< 0). Idempotente pela chave: repetir devolve o mesmo movimento. */
    @PostMapping("/goals/{id}/moves")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public MoveResource move(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @RequestHeader("Idempotency-Key") String key, @Valid @RequestBody MoveRequest in) {
        UUID owner = users.resolve(jwt);
        if (key == null || key.isBlank() || key.length() > 128) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Idempotency-Key inválida");
        if (in.amountCents() == 0) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "O valor não pode ser zero.");
        long saved = lockGoal(owner, id);
        var existing = jdbc.query("SELECT id, goal_id, amount_cents, moved_on, created_at FROM savings_move WHERE owner_id = ? AND idempotency_key = ?", (rs, r) -> mapMove(rs), owner, key);
        if (!existing.isEmpty()) {
            MoveResource m = existing.getFirst();
            if (!m.goalId().equals(id) || m.amountCents() != in.amountCents() || !m.movedOn().equals(in.movedOn()))
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Idempotency-Key já usado com outros dados");
            return m;
        }
        if (saved + in.amountCents() < 0) throw new ResponseStatusException(HttpStatus.CONFLICT, "Não dá para retirar mais do que está guardado nesta caixinha.");
        Integer count = jdbc.queryForObject("SELECT count(*) FROM savings_move WHERE owner_id = ?", Integer.class, owner);
        if (count != null && count >= MAX_MOVES) throw new ResponseStatusException(HttpStatus.CONFLICT, "Limite de movimentos atingido.");
        UUID moveId = UUID.randomUUID();
        jdbc.update("INSERT INTO savings_move (id, owner_id, goal_id, amount_cents, moved_on, idempotency_key) VALUES (?, ?, ?, ?, ?, ?)",
            moveId, owner, id, in.amountCents(), in.movedOn(), key);
        audit.record(owner, in.amountCents() > 0 ? "savings.deposit" : "savings.withdraw", "savings_move", moveId);
        return jdbc.queryForObject("SELECT id, goal_id, amount_cents, moved_on, created_at FROM savings_move WHERE id = ?", (rs, r) -> mapMove(rs), moveId);
    }

    /** Desfaz um movimento. Recusa se a caixinha ficaria negativa (ex.: desfazer um guardado que já foi retirado). */
    @DeleteMapping("/moves/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void undo(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        var found = jdbc.query("SELECT id, goal_id, amount_cents, moved_on, created_at FROM savings_move WHERE id = ? AND owner_id = ?", (rs, r) -> mapMove(rs), id, owner);
        if (found.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        MoveResource m = found.getFirst();
        long saved = lockGoal(owner, m.goalId());
        if (saved - m.amountCents() < 0) throw new ResponseStatusException(HttpStatus.CONFLICT, "Desfazer deixaria a caixinha negativa. Desfaça antes as retiradas feitas depois.");
        jdbc.update("DELETE FROM savings_move WHERE id = ? AND owner_id = ?", id, owner);
        audit.record(owner, "savings.undo", "savings_move", id);
    }

    @PutMapping("/plan")
    @Transactional
    public PlanResource savePlan(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody PlanRequest in) {
        UUID owner = users.resolve(jwt);
        jdbc.update("""
            INSERT INTO savings_plan (owner_id, monthly_cents, monthly_rate, months) VALUES (?, ?, ?, ?)
            ON CONFLICT (owner_id) DO UPDATE SET monthly_cents = EXCLUDED.monthly_cents, monthly_rate = EXCLUDED.monthly_rate, months = EXCLUDED.months, updated_at = now()
            """, owner, in.monthlyCents(), BigDecimal.valueOf(in.monthlyRate()), in.months());
        audit.record(owner, "savings.plan", "app_user", owner);
        return plan(owner);
    }

    /** Trava a caixinha (dono conferido) e devolve o total guardado nela. */
    private long lockGoal(UUID owner, UUID goalId) {
        var locked = jdbc.query("SELECT id FROM savings_goal WHERE id = ? AND owner_id = ? FOR UPDATE", (rs, r) -> rs.getObject("id", UUID.class), goalId, owner);
        if (locked.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        Long saved = jdbc.queryForObject("SELECT COALESCE(sum(amount_cents), 0) FROM savings_move WHERE goal_id = ?", Long.class, goalId);
        return saved == null ? 0 : saved;
    }
    private static final String GOAL_SQL = """
        SELECT g.id, g.name, g.kind, g.target_cents, g.created_at, COALESCE((SELECT sum(m.amount_cents) FROM savings_move m WHERE m.goal_id = g.id), 0) AS saved
        FROM savings_goal g WHERE g.owner_id = ?""";
    private List<GoalResource> goals(UUID owner) { return jdbc.query(GOAL_SQL + " ORDER BY g.created_at, g.id", (rs, r) -> mapGoal(rs), owner); }
    private GoalResource goal(UUID owner, UUID id) { return jdbc.queryForObject(GOAL_SQL + " AND g.id = ?", (rs, r) -> mapGoal(rs), owner, id); }
    private PlanResource plan(UUID owner) {
        var p = jdbc.query("SELECT monthly_cents, monthly_rate, months, updated_at FROM savings_plan WHERE owner_id = ?",
            (rs, r) -> new PlanResource(rs.getLong("monthly_cents"), rs.getBigDecimal("monthly_rate").doubleValue(), rs.getInt("months"), rs.getTimestamp("updated_at").toInstant()), owner);
        return p.isEmpty() ? new PlanResource(0, 0.8, 24, null) : p.getFirst();
    }
    private static GoalResource mapGoal(ResultSet rs) throws SQLException {
        return new GoalResource(rs.getObject("id", UUID.class), rs.getString("name"), rs.getString("kind"), rs.getLong("target_cents"), rs.getLong("saved"), rs.getTimestamp("created_at").toInstant());
    }
    private static MoveResource mapMove(ResultSet rs) throws SQLException {
        return new MoveResource(rs.getObject("id", UUID.class), rs.getObject("goal_id", UUID.class), rs.getLong("amount_cents"), rs.getObject("moved_on", LocalDate.class), rs.getTimestamp("created_at").toInstant());
    }
}
