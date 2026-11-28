package br.com.quita.integration;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

import br.com.quita.connections.ConnectionProvider;
import br.com.quita.connections.ConnectionStatus;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.*;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Ciclo de uma conexão com um provedor FICTÍCIO que existe só nos testes (ambiente "teste").
 * Verifica: nada fica "conectado" sem evento assinado, repetição não duplica, evento velho é recusado,
 * dado antigo vira desatualizado, consentimento vencido vira expirado e revogação para novas coletas.
 */
@SpringBootTest(properties = "spring.security.oauth2.resourceserver.jwt.issuer-uri=http://127.0.0.1:9/issuer-de-teste")
@Testcontainers
class ConnectionsIntegrationTest {
    @Container @ServiceConnection
    static PostgreSQLContainer postgres = new PostgreSQLContainer("postgres:18");
    static final String SECRET = "segredo-do-provedor-de-teste";
    static final List<String> revoked = Collections.synchronizedList(new ArrayList<>());

    @TestConfiguration
    static class FakeProviderConfig {
        @Bean ConnectionProvider provedorDeTeste() {
            return new ConnectionProvider() {
                public String id() { return "teste"; }
                public String displayName() { return "Provedor fictício"; }
                public String environment() { return "teste"; }
                public ConsentStart startConsent(UUID id, String institution) { return new ConsentStart("ref-" + id, "https://provedor.invalid/consent/" + id, Instant.now().plusSeconds(3600)); }
                public void revoke(String ref) { revoked.add(ref); }
                public boolean verifySignature(byte[] body, String sig) { return hmac(body).equals(sig); }
                public ProviderEvent parse(byte[] body) {
                    JsonNode n = JsonMapper.builder().build().readTree(body);
                    return new ProviderEvent(n.path("id").asString(), n.path("ref").asString(), ConnectionStatus.valueOf(n.path("status").asString()),
                        Instant.parse(n.path("at").asString()), n.hasNonNull("expires") ? Instant.parse(n.path("expires").asString()) : null, null);
                }
            };
        }
    }

    static String hmac(byte[] body) {
        try { Mac mac = Mac.getInstance("HmacSHA256"); mac.init(new SecretKeySpec(SECRET.getBytes(StandardCharsets.UTF_8), "HmacSHA256")); return HexFormat.of().formatHex(mac.doFinal(body)); }
        catch (Exception e) { throw new IllegalStateException(e); }
    }

    @Autowired WebApplicationContext context;
    @Autowired JdbcTemplate db;
    MockMvc mvc; final JsonMapper json = JsonMapper.builder().build();
    String a, b;

    @BeforeEach void setUp() {
        mvc = MockMvcBuilders.webAppContextSetup(context).apply(SecurityMockMvcConfigurers.springSecurity()).build();
        a = "conn-a-" + UUID.randomUUID(); b = "conn-b-" + UUID.randomUUID();
    }

    MvcResult call(MockHttpServletRequestBuilder req, String subject, String body, int expected) throws Exception {
        if (subject != null) req = req.with(jwt().jwt(j -> j.subject(subject)));
        if (body != null) req = req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        String what = r.getRequest().getMethod() + " " + r.getRequest().getRequestURI();
        assertEquals(expected, r.getResponse().getStatus(), () -> what + " -> " + r.getResponse().getContentType());
        return r;
    }
    JsonNode body(MvcResult r) throws Exception { return json.readTree(r.getResponse().getContentAsString()); }
    MvcResult webhook(String payload, String signature, int expected) throws Exception {
        return mvc.perform(post("/api/v1/webhooks/teste").header("X-Signature", signature).contentType(MediaType.APPLICATION_JSON).content(payload))
            .andReturn().getResponse().getStatus() == expected ? null : fail("webhook esperava " + expected);
    }
    String event(String id, String ref, String status, Instant at, Instant expires) {
        return "{\"id\":\"" + id + "\",\"ref\":\"" + ref + "\",\"status\":\"" + status + "\",\"at\":\"" + at + "\"" + (expires == null ? "" : ",\"expires\":\"" + expires + "\"") + "}";
    }
    JsonNode only(String subject) throws Exception { return body(call(get("/api/v1/connections"), subject, null, 200)).path("connections").get(0); }

    @Test
    void cicloCompletoComEstadosHonestos() throws Exception {
        JsonNode view = body(call(get("/api/v1/connections"), a, null, 200));
        assertEquals("teste", view.path("providers").get(0).path("environment").asString());
        JsonNode started = body(call(post("/api/v1/connections/consent"), a, "{\"provider\":\"teste\",\"institution\":\"Banco Teste\"}", 202));
        assertEquals("AGUARDANDO_CONSENTIMENTO", started.path("connection").path("status").asString());
        assertTrue(started.path("redirectUrl").asString().startsWith("https://provedor.invalid/"));
        String id = started.path("connection").path("id").asString(), ref = "ref-" + id;
        Thread.sleep(5);

        // Sem assinatura válida nada muda.
        String ok = event("e1", ref, "CONECTADO", Instant.now(), null);
        webhook(ok, "assinatura-falsa", 401);
        assertEquals("AGUARDANDO_CONSENTIMENTO", only(a).path("status").asString());
        // Evento autenticado conecta e registra o horário real.
        webhook(ok, hmac(ok.getBytes()), 202);
        assertEquals("CONECTADO", only(a).path("status").asString());
        assertFalse(only(a).path("lastSyncAt").isNull());
        // Repetir o mesmo evento não reaplica nada.
        assertEquals("duplicado", body(mvc.perform(post("/api/v1/webhooks/teste").header("X-Signature", hmac(ok.getBytes())).contentType(MediaType.APPLICATION_JSON).content(ok)).andReturn()).path("status").asString());
        assertEquals(1, db.queryForObject("SELECT count(*) FROM webhook_event WHERE provider='teste' AND event_id='e1'", Integer.class));
        // Evento antigo (fora da janela) é recusado.
        String old = event("e-old", ref, "ERRO", Instant.now().minusSeconds(3600), null);
        webhook(old, hmac(old.getBytes()), 400);
        assertEquals("CONECTADO", only(a).path("status").asString());
        // Outra pessoa não vê nem revoga.
        assertEquals(0, body(call(get("/api/v1/connections"), b, null, 200)).path("connections").size());
        call(delete("/api/v1/connections/" + id), b, null, 404);
        // Dado com mais de 24 h aparece como desatualizado, sem depender de evento.
        db.update("UPDATE connection SET last_sync_at = now() - interval '30 hours' WHERE id = ?::uuid", id);
        assertEquals("DESATUALIZADO", only(a).path("status").asString());
        // Consentimento vencido aparece como expirado.
        db.update("UPDATE connection SET consent_expires_at = now() - interval '1 minute' WHERE id = ?::uuid", id);
        assertEquals("EXPIRADO", only(a).path("status").asString());
        // Revogar avisa o provedor e nenhum evento posterior reativa a conexão.
        call(delete("/api/v1/connections/" + id), a, null, 204);
        assertTrue(revoked.contains(ref));
        assertEquals("REVOGADO", only(a).path("status").asString());
        String later = event("e2", ref, "CONECTADO", Instant.now().plusSeconds(1), null);
        webhook(later, hmac(later.getBytes()), 202);
        assertEquals("REVOGADO", only(a).path("status").asString());
    }
}
