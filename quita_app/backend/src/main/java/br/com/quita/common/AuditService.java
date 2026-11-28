package br.com.quita.common;

import br.com.quita.errors.CorrelationIdFilter;
import java.util.UUID;
import org.slf4j.MDC;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/** Trilha de auditoria: ator, ação, recurso, horário e correlação. Nunca guarda tokens nem valores financeiros. */
@Service
public class AuditService {
    private final JdbcTemplate jdbc;
    public AuditService(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public void record(UUID actor, String action, String resourceType, UUID resourceId) {
        jdbc.update("INSERT INTO audit_event (id, actor_id, action, resource_type, resource_id, correlation_id) VALUES (?, ?, ?, ?, ?, ?)",
            UUID.randomUUID(), actor, action, resourceType, resourceId, MDC.get(CorrelationIdFilter.MDC_KEY));
    }
}
