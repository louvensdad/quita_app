package br.com.quita.identity;

import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.stereotype.Service;

@Service
public class CurrentUserService {
    private final JdbcTemplate jdbc;
    public CurrentUserService(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    /** Creates the local profile on first authenticated use. Ownership always comes from the verified JWT. */
    public UUID resolve(Jwt jwt) {
        String subject = jwt.getSubject();
        if (subject == null || subject.isBlank()) throw new IllegalArgumentException("Token sem subject");
        String name = jwt.getClaimAsString("name");
        if (name != null && name.length() > 120) name = name.substring(0, 120);
        return jdbc.queryForObject("""
            INSERT INTO app_user (id, oidc_subject, display_name)
            VALUES (?, ?, ?)
            ON CONFLICT (oidc_subject) DO UPDATE SET oidc_subject = EXCLUDED.oidc_subject
            RETURNING id
            """, (rs, rowNum) -> rs.getObject("id", UUID.class), UUID.randomUUID(), subject, name);
    }
}
