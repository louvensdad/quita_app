package br.com.quita.connections;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** Estado verdadeiro das conexões. Sem provedor configurado, a lista de provedores vem vazia e nada pode ser conectado. */
@RestController
@RequestMapping("/api/v1/connections")
public class ConnectionController {
    /** Dados mais antigos que isto aparecem como desatualizados, mesmo que o último estado tenha sido "conectado". */
    static final Duration STALE_AFTER = Duration.ofHours(24);
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    private final Map<String, ConnectionProvider> providers = new LinkedHashMap<>();

    public ConnectionController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit, org.springframework.beans.factory.ObjectProvider<ConnectionProvider> configured) {
        this.jdbc = jdbc; this.users = users; this.audit = audit;
        configured.orderedStream().forEach(p -> providers.put(p.id(), p));
    }

    public record ProviderInfo(String id, String name, String environment) { }
    public record ConnectionResource(UUID id, String provider, String institution, ConnectionStatus status,
        Instant lastSyncAt, Instant consentExpiresAt, String lastError, Instant updatedAt) { }
    public record ConnectionsView(List<ProviderInfo> providers, List<ConnectionResource> connections, String note) { }
    public record ConsentRequest(@NotBlank @Size(max = 40) String provider, @NotBlank @Size(max = 120) String institution) { }
    public record ConsentResponse(ConnectionResource connection, String redirectUrl) { }

    @GetMapping
    public ConnectionsView list(@AuthenticationPrincipal Jwt jwt) {
        UUID owner = users.resolve(jwt);
        List<ConnectionResource> rows = jdbc.query("""
            SELECT id, provider, institution, status, last_sync_at, consent_expires_at, last_error, updated_at
            FROM connection WHERE owner_id = ? ORDER BY created_at DESC""", (rs, i) -> map(rs), owner);
        String note = providers.isEmpty()
            ? "Nenhum provedor de Open Finance está configurado neste ambiente. Nenhuma conta bancária está conectada."
            : "Os estados vêm do provedor. Dados antigos aparecem como desatualizados.";
        return new ConnectionsView(providers.values().stream().map(p -> new ProviderInfo(p.id(), p.displayName(), p.environment())).toList(), rows, note);
    }

    @PostMapping("/consent")
    @ResponseStatus(HttpStatus.ACCEPTED)
    @Transactional
    public ConsentResponse startConsent(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ConsentRequest in) {
        ConnectionProvider provider = providers.get(in.provider());
        if (provider == null) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,
            providers.isEmpty() ? "Nenhum provedor de Open Finance está configurado neste ambiente." : "Provedor desconhecido.");
        UUID owner = users.resolve(jwt), id = UUID.randomUUID();
        var start = provider.startConsent(id, in.institution().trim());
        jdbc.update("""
            INSERT INTO connection (id, owner_id, provider, institution, status, external_ref, consent_expires_at)
            VALUES (?, ?, ?, ?, 'AGUARDANDO_CONSENTIMENTO', ?, ?)""",
            id, owner, provider.id(), in.institution().trim(), start.externalRef(), start.expiresAt() == null ? null : Timestamp.from(start.expiresAt()));
        audit.record(owner, "connection.consent_start", "connection", id);
        return new ConsentResponse(find(id, owner), start.redirectUrl());
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void revoke(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        ConnectionResource c = find(id, owner);
        String ref = jdbc.queryForObject("SELECT external_ref FROM connection WHERE id = ?", String.class, id);
        ConnectionProvider provider = providers.get(c.provider());
        if (provider != null && ref != null) provider.revoke(ref);
        jdbc.update("UPDATE connection SET status = 'REVOGADO', updated_at = now() WHERE id = ? AND owner_id = ?", id, owner);
        audit.record(owner, "connection.revoke", "connection", id);
    }

    private ConnectionResource find(UUID id, UUID owner) {
        var rows = jdbc.query("""
            SELECT id, provider, institution, status, last_sync_at, consent_expires_at, last_error, updated_at
            FROM connection WHERE id = ? AND owner_id = ?""", (rs, i) -> map(rs), id, owner);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        return rows.getFirst();
    }

    /** O estado exibido nunca é mais otimista que os fatos: consentimento vencido vira expirado; dado velho vira desatualizado. */
    static ConnectionStatus effective(ConnectionStatus stored, Instant lastSync, Instant expires, Instant now) {
        if (stored == ConnectionStatus.REVOGADO || stored == ConnectionStatus.ERRO) return stored;
        if (expires != null && !expires.isAfter(now)) return ConnectionStatus.EXPIRADO;
        if (stored == ConnectionStatus.CONECTADO && (lastSync == null || lastSync.isBefore(now.minus(STALE_AFTER)))) return ConnectionStatus.DESATUALIZADO;
        return stored;
    }

    private ConnectionResource map(java.sql.ResultSet rs) throws java.sql.SQLException {
        Instant last = ts(rs.getTimestamp("last_sync_at")), exp = ts(rs.getTimestamp("consent_expires_at"));
        return new ConnectionResource(rs.getObject("id", UUID.class), rs.getString("provider"), rs.getString("institution"),
            effective(ConnectionStatus.valueOf(rs.getString("status")), last, exp, Instant.now()), last, exp,
            rs.getString("last_error"), ts(rs.getTimestamp("updated_at")));
    }
    private static Instant ts(Timestamp t) { return t == null ? null : t.toInstant(); }
}
