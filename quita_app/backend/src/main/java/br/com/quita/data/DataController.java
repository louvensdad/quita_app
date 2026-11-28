package br.com.quita.data;

import br.com.quita.common.AuditService;
import br.com.quita.consents.ConsentController;
import br.com.quita.identity.CurrentUserService;
import jakarta.validation.Valid;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** Portabilidade e exclusão (LGPD): exportar, validar e importar sem duplicar, e apagar os dados da conta. */
@RestController
@RequestMapping("/api/v1/data")
public class DataController {
    public static final String ERASE_CONFIRMATION = "APAGAR MEUS DADOS";
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public DataController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    public record ImportReport(int debtsCreated, int debtsExisting, int paymentsCreated, int paymentsExisting,
        int paymentsWithoutDebt, String budget, boolean applied, int goalsCreated, int goalsExisting, int movesCreated, int movesExisting) { }
    public record EraseRequest(String confirmation) { }

    @GetMapping("/export")
    public Map<String, Object> export(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("format", "quita-conta-v1");
        out.put("exportedAt", Instant.now().toString());
        out.put("note", "Valores em centavos. Registros manuais não comprovam pagamento ao credor.");
        out.put("profile", jdbc.queryForMap("SELECT id, display_name, locale, timezone, created_at FROM app_user WHERE id = ?", owner));
        out.put("budget", jdbc.queryForList("SELECT income_cents, essentials_cents, reserve_cents, pay_day, version, updated_at FROM budget WHERE owner_id = ?", owner).stream().findFirst().orElse(null));
        out.put("debts", jdbc.queryForList("""
            SELECT id, COALESCE(import_key, id::text) AS import_key, creditor, name, balance_cents, monthly_rate, minimum_cents, due_day,
                   essential_risk, status, source, confirmed_at, version, created_at, updated_at
            FROM debt WHERE owner_id = ? ORDER BY created_at, id""", owner));
        out.put("payments", jdbc.queryForList("""
            SELECT p.id, p.debt_id, COALESCE(d.import_key, d.id::text) AS debt_import_key, p.amount_cents, p.paid_on, p.source, p.status,
                   p.idempotency_key, p.reversed_payment_id, p.created_at
            FROM payment p JOIN debt d ON d.id = p.debt_id WHERE p.owner_id = ? ORDER BY p.created_at, p.id""", owner));
        out.put("balanceAdjustments", jdbc.queryForList("""
            SELECT a.id, a.debt_id, COALESCE(d.import_key, d.id::text) AS debt_import_key, a.previous_cents, a.new_cents,
                   a.adjusted_on, a.source, a.status, a.reverses_id, a.reversed_by_id, a.idempotency_key, a.created_at
            FROM balance_adjustment a JOIN debt d ON d.id = a.debt_id WHERE a.owner_id = ? ORDER BY a.created_at, a.id""", owner));
        out.put("plans", jdbc.queryForList("SELECT id, version, strategy, budget_cents, assumptions::text AS assumptions, result::text AS result, engine_version, created_at FROM plan_version WHERE owner_id = ? ORDER BY version", owner));
        out.put("scenarios", jdbc.queryForList("SELECT id, name, parameters::text AS parameters, result::text AS result, created_at FROM scenario WHERE owner_id = ? ORDER BY created_at", owner));
        out.put("savingsGoals", jdbc.queryForList("SELECT id, COALESCE(import_key, id::text) AS import_key, name, kind, target_cents, created_at FROM savings_goal WHERE owner_id = ? ORDER BY created_at, id", owner));
        out.put("savingsMoves", jdbc.queryForList("""
            SELECT m.id, m.goal_id, COALESCE(g.import_key, g.id::text) AS goal_import_key, m.amount_cents, m.moved_on, m.idempotency_key, m.created_at
            FROM savings_move m JOIN savings_goal g ON g.id = m.goal_id WHERE m.owner_id = ? ORDER BY m.created_at, m.id""", owner));
        out.put("savingsPlan", jdbc.queryForList("SELECT monthly_cents, monthly_rate, months, updated_at FROM savings_plan WHERE owner_id = ?", owner).stream().findFirst().orElse(null));
        out.put("consents", jdbc.queryForList("SELECT id, purpose, terms_version, granted_at, revoked_at FROM consent WHERE owner_id = ? ORDER BY granted_at", owner));
        audit.record(owner, "data.export", "app_user", owner);
        return out;
    }

    /** Valida e conta o que seria criado. Não grava dívidas, pagamentos nem orçamento (só o perfil no primeiro acesso). */
    @PostMapping("/import/preview")
    @Transactional
    public ImportReport preview(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ImportRequest in) {
        return run(users.resolve(jwt), in, false);
    }

    /** Importa após confirmação. Exige consentimento DATA_SYNC ativo. Repetir a mesma cópia não duplica nada. */
    @PostMapping("/import")
    @Transactional
    public ImportReport importData(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ImportRequest in) {
        UUID owner = users.resolve(jwt);
        if (!ConsentController.activeCurrent(jdbc, owner, ConsentController.DATA_SYNC))
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, ConsentController.active(jdbc, owner, ConsentController.DATA_SYNC)
                ? "Os termos de sincronização mudaram (agora incluem as caixinhas). Autorize de novo antes de importar."
                : "Autorize a sincronização dos dados antes de importar.");
        ImportReport report = run(owner, in, true);
        audit.record(owner, "data.import", "app_user", owner);
        return report;
    }

    /** Apaga orçamento, dívidas, pagamentos, ajustes de saldo, planos, cenários, caixinhas, consentimentos e o perfil. A conta no provedor de login continua existindo. */
    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void erase(@AuthenticationPrincipal Jwt jwt, @RequestBody EraseRequest in) {
        if (in == null || !ERASE_CONFIRMATION.equals(in.confirmation()))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Digite \"" + ERASE_CONFIRMATION + "\" para confirmar.");
        UUID owner = users.resolve(jwt);
        jdbc.update("UPDATE payment SET reversed_payment_id = NULL WHERE owner_id = ?", owner);
        jdbc.update("UPDATE balance_adjustment SET reverses_id = NULL, reversed_by_id = NULL WHERE owner_id = ?", owner);
        for (String table : List.of("savings_move", "savings_goal", "savings_plan", "payment", "balance_adjustment", "debt", "budget", "plan_version", "scenario", "consent"))
            jdbc.update("DELETE FROM " + table + " WHERE owner_id = ?", owner);
        jdbc.update("DELETE FROM app_user WHERE id = ?", owner);
        audit.record(owner, "data.erase", "app_user", owner);
    }

    private ImportReport run(UUID owner, ImportRequest in, boolean apply) {
        Set<String> keys = new HashSet<>();
        for (var d : in.debts()) if (!keys.add(d.importKey())) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Há dívidas com importKey repetida.");
        Set<String> goalKeys = new HashSet<>(), moveKeys = new HashSet<>();
        for (var g : in.goals()) if (!goalKeys.add(g.importKey())) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Há caixinhas com importKey repetida.");
        for (var m : in.moves()) {
            if (!moveKeys.add(m.importKey())) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Há movimentos de caixinha com importKey repetida.");
            if (m.amountCents() == 0) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Movimento de caixinha com valor zero.");
        }
        Set<String> paymentKeys = new HashSet<>();
        for (var p : in.payments()) if (!paymentKeys.add(p.importKey())) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Há pagamentos com importKey repetida.");

        Map<String, UUID> debtIds = new HashMap<>();
        int debtsCreated = 0, debtsExisting = 0;
        for (var d : in.debts()) {
            UUID existing = findDebt(owner, d.importKey());
            if (existing != null) { debtsExisting++; debtIds.put(d.importKey(), existing); continue; }
            debtsCreated++;
            if (!apply) { debtIds.put(d.importKey(), null); continue; }
            UUID id = UUID.randomUUID();
            jdbc.update("""
                INSERT INTO debt (id, owner_id, creditor, name, balance_cents, monthly_rate, minimum_cents, due_day, essential_risk, source, import_key, confirmed_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'IMPORT', ?, ?)""",
                id, owner, d.creditor() == null || d.creditor().isBlank() ? d.name().trim() : d.creditor().trim(), d.name().trim(),
                d.balanceCents(), d.monthlyRate() == null ? null : BigDecimal.valueOf(d.monthlyRate()), d.minimumCents(),
                d.dueDay(), d.essentialRisk(), d.importKey(), d.confirmedAt());
            debtIds.put(d.importKey(), id);
        }
        int paymentsCreated = 0, paymentsExisting = 0, orphan = 0;
        for (var p : in.payments()) {
            if (!debtIds.containsKey(p.debtImportKey()) && findDebt(owner, p.debtImportKey()) == null) { orphan++; continue; }
            UUID debtId = debtIds.containsKey(p.debtImportKey()) ? debtIds.get(p.debtImportKey()) : findDebt(owner, p.debtImportKey());
            Boolean exists = jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM payment WHERE owner_id = ? AND idempotency_key = ?)", Boolean.class, owner, p.importKey());
            if (Boolean.TRUE.equals(exists)) { paymentsExisting++; continue; }
            paymentsCreated++;
            if (apply) jdbc.update("""
                INSERT INTO payment (id, owner_id, debt_id, amount_cents, paid_on, source, idempotency_key, status)
                VALUES (?, ?, ?, ?, ?, 'IMPORT', ?, 'RECORDED') ON CONFLICT (owner_id, idempotency_key) DO NOTHING""",
                UUID.randomUUID(), owner, debtId, p.amountCents(), p.paidOn(), p.importKey());
        }
        String budget = "não informado";
        if (in.budget() != null) {
            boolean has = Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM budget WHERE owner_id = ?)", Boolean.class, owner));
            var b = in.budget();
            if (has) budget = "mantido (a conta já tem orçamento)";
            else if (b.essentialsCents() + b.reserveCents() > b.incomeCents()) budget = "ignorado (essenciais e reserva passam da renda)";
            else {
                budget = "criado";
                if (apply) jdbc.update("INSERT INTO budget (id, owner_id, income_cents, essentials_cents, reserve_cents, pay_day) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (owner_id) DO NOTHING",
                    UUID.randomUUID(), owner, b.incomeCents(), b.essentialsCents(), b.reserveCents(), b.payDay());
            }
        }
        int[] savings = importSavings(owner, in, apply);
        return new ImportReport(debtsCreated, debtsExisting, paymentsCreated, paymentsExisting, orphan, budget, apply, savings[0], savings[1], savings[2], savings[3]);
    }

    /**
     * Caixinhas e movimentos, sem duplicar (importKey). Movimentos de caixinha desconhecida são recusados, e nenhuma
     * caixinha pode terminar negativa. Devolve {caixinhas criadas, existentes, movimentos criados, existentes}.
     */
    private int[] importSavings(UUID owner, ImportRequest in, boolean apply) {
        Map<String, UUID> goalIds = new HashMap<>();
        Map<String, Long> balance = new HashMap<>();
        int created = 0, existing = 0, movesCreated = 0, movesExisting = 0;
        for (var g : in.goals()) {
            UUID found = findGoal(owner, g.importKey());
            if (found != null) { existing++; goalIds.put(g.importKey(), found); balance.put(g.importKey(), savedIn(found)); continue; }
            created++; balance.put(g.importKey(), 0L);
            UUID id = UUID.randomUUID();
            if (apply) jdbc.update("INSERT INTO savings_goal (id, owner_id, name, kind, target_cents, import_key) VALUES (?, ?, ?, ?, ?, ?)", id, owner, g.name().trim(), g.kind(), g.targetCents(), g.importKey());
            goalIds.put(g.importKey(), id);
        }
        Integer goalCount = jdbc.queryForObject("SELECT count(*) FROM savings_goal WHERE owner_id = ?", Integer.class, owner);
        if ((goalCount == null ? 0 : goalCount) + (apply ? 0 : created) > br.com.quita.savings.SavingsController.MAX_GOALS)
            throw new ResponseStatusException(HttpStatus.CONFLICT, "A importação passaria do limite de caixinhas.");
        for (var m : in.moves()) {
            UUID goal = goalIds.containsKey(m.goalImportKey()) ? goalIds.get(m.goalImportKey()) : findGoal(owner, m.goalImportKey());
            if (goal == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Movimento de caixinha sem a caixinha correspondente.");
            balance.computeIfAbsent(m.goalImportKey(), k -> savedIn(goal));
            Boolean exists = jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM savings_move WHERE owner_id = ? AND idempotency_key = ?)", Boolean.class, owner, m.importKey());
            if (Boolean.TRUE.equals(exists)) { movesExisting++; continue; }
            movesCreated++;
            balance.merge(m.goalImportKey(), m.amountCents(), Long::sum);
            if (apply) jdbc.update("INSERT INTO savings_move (id, owner_id, goal_id, amount_cents, moved_on, idempotency_key) VALUES (?, ?, ?, ?, ?, ?)",
                UUID.randomUUID(), owner, goal, m.amountCents(), m.movedOn(), m.importKey());
        }
        if (balance.values().stream().anyMatch(v -> v < 0)) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Uma caixinha ficaria com saldo negativo.");
        return new int[] { created, existing, movesCreated, movesExisting };
    }
    private long savedIn(UUID goal) { Long v = jdbc.queryForObject("SELECT COALESCE(sum(amount_cents), 0) FROM savings_move WHERE goal_id = ?", Long.class, goal); return v == null ? 0 : v; }
    private UUID findGoal(UUID owner, String key) {
        List<UUID> byKey = jdbc.query("SELECT id FROM savings_goal WHERE owner_id = ? AND import_key = ?", (rs, r) -> rs.getObject("id", UUID.class), owner, key);
        if (!byKey.isEmpty()) return byKey.getFirst();
        try {
            List<UUID> byId = jdbc.query("SELECT id FROM savings_goal WHERE owner_id = ? AND id = ?", (rs, r) -> rs.getObject("id", UUID.class), owner, UUID.fromString(key));
            return byId.isEmpty() ? null : byId.getFirst();
        } catch (IllegalArgumentException ex) { return null; }
    }

    /** Uma dívida já existe se tem a mesma importKey ou se a importKey é o id de uma dívida da própria conta. */
    private UUID findDebt(UUID owner, String key) {
        List<UUID> byKey = jdbc.query("SELECT id FROM debt WHERE owner_id = ? AND import_key = ? AND status <> 'DELETED'", (rs, r) -> rs.getObject("id", UUID.class), owner, key);
        if (!byKey.isEmpty()) return byKey.getFirst();
        try {
            UUID asId = UUID.fromString(key);
            List<UUID> byId = jdbc.query("SELECT id FROM debt WHERE owner_id = ? AND id = ? AND status <> 'DELETED'", (rs, r) -> rs.getObject("id", UUID.class), owner, asId);
            return byId.isEmpty() ? null : byId.getFirst();
        } catch (IllegalArgumentException ex) { return null; }
    }
}
