package br.com.quita.plans;

import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/** Monta a entrada do motor a partir das dívidas ativas da conta. Ids do motor = posição + 1. */
@Service
public class AccountInputs {
    private final JdbcTemplate jdbc;
    public AccountInputs(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public record Snapshot(List<PlanRequest.DebtInput> debts, List<UUID> debtIds) { }

    public Snapshot activeDebts(UUID owner) {
        List<UUID> ids = new ArrayList<>();
        List<PlanRequest.DebtInput> debts = new ArrayList<>();
        jdbc.query("""
            SELECT id, name, balance_cents, monthly_rate, minimum_cents, essential_risk
            FROM debt WHERE owner_id = ? AND status <> 'DELETED' ORDER BY created_at, id
            """, rs -> {
                ids.add(rs.getObject("id", UUID.class));
                var rate = rs.getBigDecimal("monthly_rate");
                debts.add(new PlanRequest.DebtInput((long) ids.size(), rs.getString("name"), rs.getLong("balance_cents"),
                    rate == null ? null : rate.doubleValue(), rs.getLong("minimum_cents"), rs.getBoolean("essential_risk")));
            }, owner);
        return new Snapshot(debts, ids);
    }
}
