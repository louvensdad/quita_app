package br.com.quita.connections;

import br.com.quita.errors.CorrelationIdFilter;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import org.slf4j.MDC;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/**
 * Recebe eventos do provedor. Público, mas só aceita corpo com assinatura válida, evento recente (proteção contra
 * repetição) e id ainda não processado (idempotência). Eventos antigos nunca sobrescrevem um estado mais novo.
 */
@RestController
@RequestMapping("/api/v1/webhooks")
public class WebhookController {
    static final Duration MAX_AGE = Duration.ofMinutes(10);
    private final JdbcTemplate jdbc;
    private final Map<String, ConnectionProvider> providers = new HashMap<>();

    public WebhookController(JdbcTemplate jdbc, org.springframework.beans.factory.ObjectProvider<ConnectionProvider> configured) {
        this.jdbc = jdbc; configured.orderedStream().forEach(p -> providers.put(p.id(), p));
    }

    public record Ack(String status) { }

    @PostMapping("/{provider}")
    @ResponseStatus(HttpStatus.ACCEPTED)
    @Transactional
    public Ack receive(@PathVariable String provider, @RequestHeader(value = "X-Signature", required = false) String signature, @RequestBody byte[] body) {
        ConnectionProvider p = providers.get(provider);
        if (p == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        if (body.length > 64_000) throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, "Evento grande demais.");
        if (signature == null || !p.verifySignature(body, signature)) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Assinatura inválida.");
        ConnectionProvider.ProviderEvent e;
        try { e = p.parse(body); } catch (RuntimeException ex) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Evento em formato inválido."); }
        Instant now = Instant.now();
        if (e.eventId() == null || e.eventId().isBlank() || e.occurredAt() == null || e.status() == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Evento incompleto.");
        if (e.occurredAt().isBefore(now.minus(MAX_AGE)) || e.occurredAt().isAfter(now.plus(Duration.ofMinutes(2))))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Evento fora da janela de tempo aceita.");
        int fresh = jdbc.update("INSERT INTO webhook_event (provider, event_id, correlation_id) VALUES (?, ?, ?) ON CONFLICT DO NOTHING",
            provider, e.eventId(), MDC.get(CorrelationIdFilter.MDC_KEY));
        if (fresh == 0) return new Ack("duplicado");
        boolean synced = e.status() == ConnectionStatus.CONECTADO;
        int changed = jdbc.update("""
            UPDATE connection SET status = ?, updated_at = ?, last_error = ?,
                last_sync_at = CASE WHEN ? THEN ? ELSE last_sync_at END,
                consent_expires_at = COALESCE(?, consent_expires_at)
            WHERE provider = ? AND external_ref = ? AND status <> 'REVOGADO' AND updated_at <= ?""",
            e.status().name(), Timestamp.from(e.occurredAt()), e.error() == null ? null : e.error().substring(0, Math.min(200, e.error().length())),
            synced, Timestamp.from(e.occurredAt()), e.consentExpiresAt() == null ? null : Timestamp.from(e.consentExpiresAt()),
            provider, e.externalRef(), Timestamp.from(e.occurredAt()));
        return new Ack(changed == 1 ? "aplicado" : "ignorado");
    }
}
