package br.com.quita.consents;

import br.com.quita.common.AuditService;
import br.com.quita.identity.CurrentUserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

/** Consentimentos por finalidade. Hoje só existe DATA_SYNC: enviar dados deste aparelho para a conta. */
@RestController
@RequestMapping("/api/v1/consents")
public class ConsentController {
    public static final String DATA_SYNC = "DATA_SYNC";
    /** 2026-11-25: o envio passou a incluir as caixinhas de Guardar e investir. Autorizações de versões anteriores não valem para importar. */
    public static final String CURRENT_TERMS = "2026-11-25";
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    private final AuditService audit;
    public ConsentController(JdbcTemplate jdbc, CurrentUserService users, AuditService audit) { this.jdbc = jdbc; this.users = users; this.audit = audit; }

    public record ConsentRequest(@NotNull @Pattern(regexp = DATA_SYNC) String purpose, @NotBlank @Size(max = 20) String termsVersion) { }
    public record ConsentResource(UUID id, String purpose, String termsVersion, Instant grantedAt, Instant revokedAt) { }

    @GetMapping
    public List<ConsentResource> list(@AuthenticationPrincipal Jwt jwt) {
        return jdbc.query("SELECT id, purpose, terms_version, granted_at, revoked_at FROM consent WHERE owner_id = ? ORDER BY granted_at DESC",
            (rs, row) -> new ConsentResource(rs.getObject("id", UUID.class), rs.getString("purpose"), rs.getString("terms_version"),
                rs.getTimestamp("granted_at").toInstant(), rs.getTimestamp("revoked_at") == null ? null : rs.getTimestamp("revoked_at").toInstant()),
            users.resolve(jwt));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public ConsentResource grant(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ConsentRequest in) {
        if (!CURRENT_TERMS.equals(in.termsVersion())) throw new ResponseStatusException(HttpStatus.CONFLICT, "Os termos mudaram. Leia a versão atual antes de aceitar.");
        UUID owner = users.resolve(jwt), id = UUID.randomUUID();
        // Uma autorização ativa de termos antigos é substituída: fica revogada e a nova passa a valer.
        List<UUID> old = jdbc.query("UPDATE consent SET revoked_at = now() WHERE owner_id = ? AND purpose = ? AND revoked_at IS NULL AND terms_version <> ? RETURNING id",
            (rs, r) -> rs.getObject("id", UUID.class), owner, in.purpose(), in.termsVersion());
        for (UUID o : old) audit.record(owner, "consent.supersede", "consent", o);
        int created = jdbc.update("""
            INSERT INTO consent (id, owner_id, purpose, terms_version) VALUES (?, ?, ?, ?)
            ON CONFLICT (owner_id, purpose) WHERE revoked_at IS NULL DO NOTHING
            """, id, owner, in.purpose(), in.termsVersion());
        if (created == 1) audit.record(owner, "consent.grant", "consent", id);
        return list(jwt).stream().filter(c -> c.purpose().equals(in.purpose()) && c.revokedAt() == null).findFirst().orElseThrow();
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void revoke(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        UUID owner = users.resolve(jwt);
        if (jdbc.update("UPDATE consent SET revoked_at = now() WHERE id = ? AND owner_id = ? AND revoked_at IS NULL", id, owner) == 0)
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        audit.record(owner, "consent.revoke", "consent", id);
    }

    public static boolean active(JdbcTemplate jdbc, UUID owner, String purpose) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM consent WHERE owner_id = ? AND purpose = ? AND revoked_at IS NULL)", Boolean.class, owner, purpose));
    }

    /** Ativa e aceita na versão atual dos termos. */
    public static boolean activeCurrent(JdbcTemplate jdbc, UUID owner, String purpose) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM consent WHERE owner_id = ? AND purpose = ? AND revoked_at IS NULL AND terms_version = ?)", Boolean.class, owner, purpose, CURRENT_TERMS));
    }
}
