package br.com.quita.identity;

import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1")
public class ProfileController {
    private final JdbcTemplate jdbc;
    private final CurrentUserService users;
    public ProfileController(JdbcTemplate jdbc, CurrentUserService users) { this.jdbc = jdbc; this.users = users; }

    @GetMapping("/me")
    public Profile me(@AuthenticationPrincipal Jwt jwt) {
        UUID id = users.resolve(jwt);
        return jdbc.queryForObject("SELECT id, display_name, locale, timezone, created_at FROM app_user WHERE id = ?",
            (rs, row) -> new Profile(rs.getObject("id", UUID.class), rs.getString("display_name"),
                rs.getString("locale"), rs.getString("timezone"), rs.getTimestamp("created_at").toInstant().toString()), id);
    }
    public record Profile(UUID id, String name, String locale, String timezone, String createdAt) { }
}
