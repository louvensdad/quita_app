package br.com.quita.integration;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

import java.time.LocalDate;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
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

/** Caixinhas contra PostgreSQL real: dono pelo JWT, saldo nunca negativo, idempotência, LGPD e importação sem duplicar. */
@SpringBootTest(properties = "spring.security.oauth2.resourceserver.jwt.issuer-uri=http://127.0.0.1:9/issuer-de-teste")
@Testcontainers
class SavingsIntegrationTest {
    @Container @ServiceConnection
    static PostgreSQLContainer postgres = new PostgreSQLContainer("postgres:18");

    @Autowired WebApplicationContext context;
    @Autowired JdbcTemplate db;
    MockMvc mvc;
    final JsonMapper json = JsonMapper.builder().build();
    String a, b;
    final String today = LocalDate.now().toString();

    @BeforeEach
    void setUp() {
        mvc = MockMvcBuilders.webAppContextSetup(context).apply(SecurityMockMvcConfigurers.springSecurity()).build();
        a = "guardar-a-" + UUID.randomUUID();
        b = "guardar-b-" + UUID.randomUUID();
    }

    MvcResult call(MockHttpServletRequestBuilder req, String subject, Object body, int expected) throws Exception {
        req = req.with(jwt().jwt(j -> j.subject(subject)));
        if (body != null) req = req.contentType(MediaType.APPLICATION_JSON).content(body instanceof String s ? s : json.writeValueAsString(body));
        MvcResult r = mvc.perform(req).andReturn();
        String what = r.getRequest().getMethod() + " " + r.getRequest().getRequestURI();
        assertEquals(expected, r.getResponse().getStatus(), () -> { try { return what + " -> " + r.getResponse().getContentAsString(); } catch (Exception e) { return what; } });
        return r;
    }
    JsonNode body(MvcResult r) throws Exception { return json.readTree(r.getResponse().getContentAsString()); }
    String goal(String subject, String name, long target) throws Exception {
        return body(call(post("/api/v1/savings/goals"), subject, "{\"name\":\"%s\",\"kind\":\"reserva\",\"targetCents\":%d}".formatted(name, target), 201)).path("id").asString();
    }
    MvcResult move(String subject, String goalId, long cents, String key, int expected) throws Exception {
        return call(post("/api/v1/savings/goals/" + goalId + "/moves").header("Idempotency-Key", key), subject, "{\"amountCents\":%d,\"movedOn\":\"%s\"}".formatted(cents, today), expected);
    }

    @Test
    void guardarRetirarEDesfazerSemFicarNegativo() throws Exception {
        String g = goal(a, "Reserva", 690_000);
        move(a, g, 50_000, "k1", 201);
        move(a, g, -90_000, "k2", 409);                       // retirar mais do que guardado
        String out = body(move(a, g, -20_000, "k3", 201)).path("id").asString();
        JsonNode v = body(call(get("/api/v1/savings"), a, null, 200));
        assertEquals(30_000, v.path("totalCents").asLong());
        assertEquals(30_000, v.path("goals").get(0).path("savedCents").asLong());
        assertEquals(2, v.path("moves").size());
        String in = v.path("moves").findValues("id").stream().map(JsonNode::asString).filter(id -> !id.equals(out)).findFirst().orElseThrow();
        call(delete("/api/v1/savings/moves/" + in), a, null, 409);   // desfazer o guardado deixaria -200
        call(delete("/api/v1/savings/moves/" + out), a, null, 204);
        call(delete("/api/v1/savings/moves/" + in), a, null, 204);
        assertEquals(0, body(call(get("/api/v1/savings"), a, null, 200)).path("totalCents").asLong());
    }

    @Test
    void movimentoIdempotente() throws Exception {
        String g = goal(a, "Viagem", 0);
        String first = body(move(a, g, 10_000, "mesma", 201)).path("id").asString();
        assertEquals(first, body(move(a, g, 10_000, "mesma", 201)).path("id").asString());
        move(a, g, 12_000, "mesma", 409);
        assertEquals(10_000, body(call(get("/api/v1/savings"), a, null, 200)).path("totalCents").asLong());
    }

    @Test
    void outroUsuarioNaoVeNemMexe() throws Exception {
        String g = goal(a, "Notebook", 500_000);
        move(a, g, 1_000, "x", 201);
        assertEquals(0, body(call(get("/api/v1/savings"), b, null, 200)).path("goals").size());
        move(b, g, 1_000, "y", 404);
        call(delete("/api/v1/savings/goals/" + g), b, null, 404);
        String moveId = body(call(get("/api/v1/savings"), a, null, 200)).path("moves").get(0).path("id").asString();
        call(delete("/api/v1/savings/moves/" + moveId), b, null, 404);
    }

    @Test
    void validacaoEPlano() throws Exception {
        call(post("/api/v1/savings/goals"), a, "{\"name\":\"X\",\"kind\":\"cripto\",\"targetCents\":1}", 400);
        call(post("/api/v1/savings/goals"), a, "{\"name\":\"\",\"kind\":\"objetivo\",\"targetCents\":1}", 400);
        String g = goal(a, "Meta", 0);
        move(a, g, 0, "zero", 400);
        call(post("/api/v1/savings/goals/" + g + "/moves").header("Idempotency-Key", "futuro"), a, "{\"amountCents\":100,\"movedOn\":\"%s\"}".formatted(LocalDate.now().plusDays(3)), 400);
        JsonNode p0 = body(call(get("/api/v1/savings"), a, null, 200)).path("plan");
        assertEquals(24, p0.path("months").asInt());
        call(put("/api/v1/savings/plan"), a, "{\"monthlyCents\":145000,\"monthlyRate\":0.85,\"months\":36}", 200);
        call(put("/api/v1/savings/plan"), a, "{\"monthlyCents\":1,\"monthlyRate\":25,\"months\":36}", 400);
        JsonNode p = body(call(get("/api/v1/savings"), a, null, 200)).path("plan");
        assertEquals(145_000, p.path("monthlyCents").asLong());
        assertEquals(0.85, p.path("monthlyRate").asDouble(), 1e-9);
        assertEquals(36, p.path("months").asInt());
    }

    @Test
    void excluirCaixinhaApagaMovimentos() throws Exception {
        String g = goal(a, "Curso", 0);
        move(a, g, 5_000, "c1", 201);
        call(delete("/api/v1/savings/goals/" + g), a, null, 204);
        JsonNode v = body(call(get("/api/v1/savings"), a, null, 200));
        assertEquals(0, v.path("goals").size());
        assertEquals(0, v.path("moves").size());
    }

    @Test
    void exportarEApagarIncluemCaixinhas() throws Exception {
        String g = goal(a, "Reserva", 100_000);
        move(a, g, 7_000, "e1", 201);
        call(put("/api/v1/savings/plan"), a, "{\"monthlyCents\":1000,\"monthlyRate\":0.8,\"months\":12}", 200);
        JsonNode ex = body(call(get("/api/v1/data/export"), a, null, 200));
        assertEquals(1, ex.path("savingsGoals").size());
        assertEquals(1, ex.path("savingsMoves").size());
        assertEquals(1000, ex.path("savingsPlan").path("monthly_cents").asLong());
        String owner = db.queryForObject("SELECT id::text FROM app_user WHERE oidc_subject = ?", String.class, a);
        call(delete("/api/v1/data"), a, "{\"confirmation\":\"APAGAR MEUS DADOS\"}", 204);
        for (String t : new String[] { "savings_goal", "savings_move", "savings_plan" })
            assertEquals(0, db.queryForObject("SELECT count(*) FROM " + t + " WHERE owner_id = ?::uuid", Integer.class, owner), t);
    }

    @Test
    void autorizacaoDeTermosAntigosPrecisaSerRenovada() throws Exception {
        call(get("/api/v1/savings"), a, null, 200);   // cria o perfil
        String owner = db.queryForObject("SELECT id::text FROM app_user WHERE oidc_subject = ?", String.class, a);
        db.update("INSERT INTO consent (id, owner_id, purpose, terms_version) VALUES (?, ?::uuid, 'DATA_SYNC', '2026-11')", UUID.randomUUID(), owner);
        String vazio = "{\"budget\":null,\"debts\":[],\"payments\":[]}";
        String msg = body(call(post("/api/v1/data/import"), a, vazio, 403)).path("message").asString();
        assertTrue(msg.contains("termos"), msg);
        call(post("/api/v1/consents"), a, "{\"purpose\":\"DATA_SYNC\",\"termsVersion\":\"2026-11\"}", 409);
        call(post("/api/v1/consents"), a, "{\"purpose\":\"DATA_SYNC\",\"termsVersion\":\"2026-11-25\"}", 201);
        JsonNode list = body(call(get("/api/v1/consents"), a, null, 200));
        assertEquals(2, list.size());
        assertEquals(1, list.findValues("revokedAt").stream().filter(n -> !n.isNull()).count(), "a autorização antiga fica revogada");
        call(post("/api/v1/data/import"), a, vazio, 200);
    }

    @Test
    void importarCaixinhasSemDuplicar() throws Exception {
        call(post("/api/v1/consents"), a, "{\"purpose\":\"DATA_SYNC\",\"termsVersion\":\"2026-11-25\"}", 201);
        String payload = """
            {"budget":null,"debts":[],"payments":[],
             "savingsGoals":[{"importKey":"local:goal:1","name":"Reserva","kind":"reserva","targetCents":690000}],
             "savingsMoves":[{"importKey":"local:move:1","goalImportKey":"local:goal:1","amountCents":50000,"movedOn":"%s"},
                             {"importKey":"local:move:2","goalImportKey":"local:goal:1","amountCents":-20000,"movedOn":"%s"}]}
            """.formatted(today, today);
        JsonNode pre = body(call(post("/api/v1/data/import/preview"), a, payload, 200));
        assertEquals(1, pre.path("goalsCreated").asInt());
        assertEquals(2, pre.path("movesCreated").asInt());
        assertEquals(0, body(call(get("/api/v1/savings"), a, null, 200)).path("goals").size());   // prévia não grava
        call(post("/api/v1/data/import"), a, payload, 200);
        JsonNode again = body(call(post("/api/v1/data/import"), a, payload, 200));
        assertEquals(1, again.path("goalsExisting").asInt());
        assertEquals(2, again.path("movesExisting").asInt());
        assertEquals(0, again.path("movesCreated").asInt());
        JsonNode v = body(call(get("/api/v1/savings"), a, null, 200));
        assertEquals(1, v.path("goals").size());
        assertEquals(30_000, v.path("totalCents").asLong());

        String negativo = """
            {"budget":null,"debts":[],"payments":[],
             "savingsGoals":[{"importKey":"local:goal:9","name":"Outra","kind":"objetivo","targetCents":0}],
             "savingsMoves":[{"importKey":"local:move:9","goalImportKey":"local:goal:9","amountCents":-100,"movedOn":"%s"}]}
            """.formatted(today);
        call(post("/api/v1/data/import"), a, negativo, 400);
        assertEquals(1, body(call(get("/api/v1/savings"), a, null, 200)).path("goals").size());   // nada parcial
        call(post("/api/v1/data/import"), a, "{\"budget\":null,\"debts\":[],\"payments\":[]}", 200);  // cópia antiga, sem caixinhas
    }
}
