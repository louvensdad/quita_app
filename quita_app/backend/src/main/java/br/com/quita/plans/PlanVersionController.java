package br.com.quita.plans;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.*;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;

/** Versões gravadas do plano. O servidor calcula com as dívidas da conta; o cliente só escolhe estratégia e premissas. */
@RestController
@RequestMapping("/api/v1/plans")
public class PlanVersionController {
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final PlanEngine engine;
    private final AccountInputs inputs;
    private final ObjectMapper json;
    private final AuditService audit;

    public PlanVersionController(JdbcTemplate jdbc, CurrentUserService users, PlanEngine engine, AccountInputs inputs, ObjectMapper json, AuditService audit) {
        this.jdbc = jdbc; this.users = users; this.engine = engine; this.inputs = inputs; this.json = json; this.audit = audit;
    }

    public record SavePlanRequest(@NotNull @Pattern(regexp = "snow|avalanche") String method,
        @NotNull @PositiveOrZero Long budgetCents, @PositiveOrZero @Max(100) Double unknownRate) { }
    public record Summary(int months, boolean ok, long interestCents, long totalPaidCents, List<Long> assumed) { }
    public record SavedPlan(UUID id, long version, String method, long budgetCents, Double unknownRate,
        String engineVersion, Instant createdAt, Summary result, List<UUID> debtIds) { }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public SavedPlan save(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody SavePlanRequest in) {
        UUID owner = users.resolve(jwt);
        var snapshot = inputs.activeDebts(owner);
        var result = engine.simulate(new PlanRequest(snapshot.debts(), in.budgetCents(), in.method(), in.unknownRate(), null, null));
        var summary = new Summary(result.months(), result.ok(), result.interestCents(), result.totalPaidCents(), result.assumed());
        Map<String, Object> assumptions = new LinkedHashMap<>();
        assumptions.put("unknownRate", in.unknownRate());
        assumptions.put("note", "Estimativa. Não inclui multas, seguros, impostos, CET nem regras diárias de contrato.");
        Map<String, Object> inputSnapshot = Map.of("debts", snapshot.debts(), "debtIds", snapshot.debtIds());
        UUID id = UUID.randomUUID();
        try {
            jdbc.update("""
                INSERT INTO plan_version (id, owner_id, version, strategy, budget_cents, assumptions, input_snapshot, result, engine_version)
                VALUES (?, ?, (SELECT COALESCE(MAX(version), 0) + 1 FROM plan_version WHERE owner_id = ?), ?, ?, ?::jsonb, ?::jsonb, ?::jsonb, ?)
                """, id, owner, owner, in.method(), in.budgetCents(), json.writeValueAsString(assumptions),
                json.writeValueAsString(inputSnapshot), json.writeValueAsString(summary), result.engine());
        } catch (DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Outro plano foi salvo ao mesmo tempo. Tente novamente.");
        }
        audit.record(owner, "plan.save", "plan_version", id);
        return find(owner, id);
    }

    @GetMapping("/current")
    public SavedPlan current(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        List<UUID> ids = jdbc.query("SELECT id FROM plan_version WHERE owner_id = ? ORDER BY version DESC LIMIT 1",
            (rs, row) -> rs.getObject("id", UUID.class), owner);
        if (ids.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Nenhum plano salvo ainda.");
        return find(owner, ids.getFirst());
    }

    private SavedPlan find(UUID owner, UUID id) {
        return jdbc.queryForObject("""
            SELECT id, version, strategy, budget_cents, assumptions::text a, input_snapshot::text i, result::text r, engine_version, created_at
            FROM plan_version WHERE id = ? AND owner_id = ?
            """, (rs, row) -> {
                var assumptions = json.readTree(rs.getString("a"));
                var snapshot = json.readTree(rs.getString("i"));
                List<UUID> debtIds = new ArrayList<>();
                snapshot.path("debtIds").forEach(n -> debtIds.add(UUID.fromString(n.asString())));
                Double rate = assumptions.path("unknownRate").isNumber() ? assumptions.path("unknownRate").asDouble() : null;
                return new SavedPlan(rs.getObject("id", UUID.class), rs.getLong("version"), rs.getString("strategy"),
                    rs.getLong("budget_cents"), rate, rs.getString("engine_version"), rs.getTimestamp("created_at").toInstant(),
                    json.readValue(rs.getString("r"), Summary.class), debtIds);
            }, id, owner);
    }
}
