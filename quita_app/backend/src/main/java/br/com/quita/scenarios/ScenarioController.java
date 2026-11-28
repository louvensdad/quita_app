package br.com.quita.scenarios;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import br.com.quita.plans.AccountInputs;
import br.com.quita.plans.PlanEngine;
import br.com.quita.plans.PlanRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import tools.jackson.databind.ObjectMapper;

/** Hipóteses salvas. Guardar um cenário não altera orçamento, dívidas nem pagamentos. */
@RestController
@RequestMapping("/api/v1/scenarios")
public class ScenarioController {
    static final int MAX_PER_USER = 20;
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final PlanEngine engine;
    private final AccountInputs inputs;
    private final ObjectMapper json;
    private final AuditService audit;

    public ScenarioController(JdbcTemplate jdbc, CurrentUserService users, PlanEngine engine, AccountInputs inputs, ObjectMapper json, AuditService audit) {
        this.jdbc = jdbc; this.users = users; this.engine = engine; this.inputs = inputs; this.json = json; this.audit = audit;
    }

    public record ScenarioRequest(@NotBlank @Size(max = 60) String name, @NotNull @Pattern(regexp = "snow|avalanche") String method,
        @NotNull @PositiveOrZero Long budgetCents, @PositiveOrZero Long extraCents, @PositiveOrZero Long shockCents,
        @PositiveOrZero @Max(100) Double unknownRate, @Valid @Size(max = 8) List<PlanRequest.Adjustment> adjustments) { }
    public record ScenarioResult(int months, boolean ok, long interestCents, long totalPaidCents, int debtCount) { }
    public record ScenarioResource(UUID id, String name, ScenarioRequest parameters, ScenarioResult result, String engineVersion, Instant createdAt) { }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public ScenarioResource save(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ScenarioRequest in) {
        UUID owner = users.resolve(jwt);
        Integer count = jdbc.queryForObject("SELECT count(*) FROM scenario WHERE owner_id = ?", Integer.class, owner);
        if (count != null && count >= MAX_PER_USER) throw new ResponseStatusException(HttpStatus.CONFLICT, "Limite de " + MAX_PER_USER + " cenários. Apague um antes de salvar outro.");
        var debts = inputs.activeDebts(owner).debts();
        var r = engine.simulate(new PlanRequest(debts, in.budgetCents(), in.method(), in.unknownRate(), in.extraCents(), in.shockCents(), in.adjustments()));
        var result = new ScenarioResult(r.months(), r.ok(), r.interestCents(), r.totalPaidCents(), debts.size());
        UUID id = UUID.randomUUID();
        var params = new ScenarioRequest(in.name().trim(), in.method(), in.budgetCents(), in.extraCents(), in.shockCents(), in.unknownRate(), in.adjustments());
        jdbc.update("INSERT INTO scenario (id, owner_id, name, parameters, result, engine_version) VALUES (?, ?, ?, ?::jsonb, ?::jsonb, ?)",
            id, owner, params.name(), json.writeValueAsString(params), json.writeValueAsString(result), r.engine());
        audit.record(owner, "scenario.save", "scenario", id);
        return list(owner).stream().filter(s -> s.id().equals(id)).findFirst().orElseThrow();
    }

    @GetMapping
    public List<ScenarioResource> list(@AuthenticationPrincipal Jwt jwt) { return list(users.resolve(jwt)); }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void delete(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        if (jdbc.update("DELETE FROM scenario WHERE id = ? AND owner_id = ?", id, owner) == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        audit.record(owner, "scenario.delete", "scenario", id);
    }

    private List<ScenarioResource> list(UUID owner) {
        return jdbc.query("""
            SELECT id, name, parameters::text p, result::text r, engine_version, created_at
            FROM scenario WHERE owner_id = ? ORDER BY created_at DESC, id
            """, (rs, row) -> new ScenarioResource(rs.getObject("id", UUID.class), rs.getString("name"),
                json.readValue(rs.getString("p"), ScenarioRequest.class), json.readValue(rs.getString("r"), ScenarioResult.class),
                rs.getString("engine_version"), rs.getTimestamp("created_at").toInstant()), owner);
    }
}
