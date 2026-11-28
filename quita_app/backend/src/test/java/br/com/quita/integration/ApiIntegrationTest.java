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
import org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.JwtRequestPostProcessor;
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

/** API completa contra PostgreSQL real (migrações Flyway) com tokens JWT de teste para dois usuários. */
@SpringBootTest(properties = "spring.security.oauth2.resourceserver.jwt.issuer-uri=http://127.0.0.1:9/issuer-de-teste")
@Testcontainers
class ApiIntegrationTest {
    @Container @ServiceConnection
    static PostgreSQLContainer postgres = new PostgreSQLContainer("postgres:18");

    @Autowired WebApplicationContext context;
    @Autowired JdbcTemplate db;
    MockMvc mvc;
    final JsonMapper json = JsonMapper.builder().build();
    String a, b;

    @BeforeEach
    void setUp() {
        mvc = MockMvcBuilders.webAppContextSetup(context).apply(SecurityMockMvcConfigurers.springSecurity()).build();
        a = "usuario-a-" + UUID.randomUUID();
        b = "usuario-b-" + UUID.randomUUID();
    }

    JwtRequestPostProcessor as(String subject) { return jwt().jwt(j -> j.subject(subject).claim("name", "Pessoa " + subject.substring(0, 9))); }

    MvcResult call(MockHttpServletRequestBuilder req, String subject, Object body, int expected) throws Exception {
        if (subject != null) req = req.with(as(subject));
        if (body != null) req = req.contentType(MediaType.APPLICATION_JSON).content(body instanceof String s ? s : json.writeValueAsString(body));
        MvcResult r = mvc.perform(req).andReturn();
        String what = r.getRequest().getMethod() + " " + r.getRequest().getRequestURI();
        assertEquals(expected, r.getResponse().getStatus(), () -> what + " -> " + contentOf(r));
        return r;
    }
    static String contentOf(MvcResult r) { try { return r.getResponse().getContentAsString(); } catch (Exception e) { return ""; } }
    JsonNode body(MvcResult r) throws Exception { return json.readTree(r.getResponse().getContentAsString()); }

    String debt(String name, long balance, Double rate, long minimum) {
        return """
            {"creditor":"Banco","name":"%s","balanceCents":%d,"monthlyRate":%s,"minimumCents":%d,"dueDay":31,"essentialRisk":false}
            """.formatted(name, balance, rate == null ? "null" : rate.toString(), minimum);
    }

    @Test
    void semTokenRecebe401ComEnvelopePadrao() throws Exception {
        var r = call(get("/api/v1/debts"), null, null, 401);
        assertEquals("UNAUTHORIZED", body(r).path("code").asString());
        assertFalse(body(r).path("correlation_id").asString().isBlank());
    }

    @Test
    void usuarioBNaoLeAlteraNemApagaDadosDeA() throws Exception {
        String debtId = body(call(post("/api/v1/debts"), a, debt("Cartão A", 100_000, 8.0, 10_000), 201)).path("id").asString();
        call(put("/api/v1/budget").header("If-None-Match", "*"), a, """
            {"incomeCents":400000,"essentialsCents":200000,"reserveCents":20000,"payDay":5}""", 200);
        String paymentId = body(call(post("/api/v1/debts/" + debtId + "/payments").header("Idempotency-Key", "k1"), a,
            "{\"amountCents\":5000,\"paidOn\":\"" + LocalDate.now() + "\"}", 201)).path("id").asString();
        String scenarioId = body(call(post("/api/v1/scenarios"), a, "{\"name\":\"Bico\",\"method\":\"snow\",\"budgetCents\":30000}", 201)).path("id").asString();
        call(post("/api/v1/plans"), a, "{\"method\":\"snow\",\"budgetCents\":30000}", 201);
        String consentId = body(call(post("/api/v1/consents"), a, "{\"purpose\":\"DATA_SYNC\",\"termsVersion\":\"2026-11-25\"}", 201)).path("id").asString();

        assertEquals(0, body(call(get("/api/v1/debts"), b, null, 200)).size());
        call(get("/api/v1/debts/" + debtId), b, null, 404);
        call(patch("/api/v1/debts/" + debtId).header("If-Match", "\"1\""), b, debt("Invadido", 1, null, 1), 404);
        call(post("/api/v1/debts/" + debtId + "/confirm-balance"), b, null, 404);
        call(delete("/api/v1/debts/" + debtId), b, null, 404);
        call(post("/api/v1/debts/" + debtId + "/payments").header("Idempotency-Key", "kb"), b, "{\"amountCents\":1,\"paidOn\":\"" + LocalDate.now() + "\"}", 404);
        call(post("/api/v1/payments/" + paymentId + "/reversal"), b, null, 404);
        assertEquals(0, body(call(get("/api/v1/payments"), b, null, 200)).path("items").size());
        call(get("/api/v1/budget"), b, null, 404);
        assertEquals(0, body(call(get("/api/v1/scenarios"), b, null, 200)).size());
        call(delete("/api/v1/scenarios/" + scenarioId), b, null, 404);
        call(get("/api/v1/plans/current"), b, null, 404);
        call(delete("/api/v1/consents/" + consentId), b, null, 404);
        JsonNode exportB = body(call(get("/api/v1/data/export"), b, null, 200));
        assertEquals(0, exportB.path("debts").size());
        assertEquals(0, exportB.path("payments").size());
        assertFalse(exportB.toString().contains("Cartão A"));
        call(delete("/api/v1/data"), b, "{\"confirmation\":\"APAGAR MEUS DADOS\"}", 204);

        // Nada de A mudou depois das tentativas e da exclusão de B.
        JsonNode exportA = body(call(get("/api/v1/data/export"), a, null, 200));
        assertEquals(1, exportA.path("debts").size());
        assertEquals("Cartão A", exportA.path("debts").get(0).path("name").asString());
        assertEquals(1, exportA.path("payments").size());
        assertEquals(1, exportA.path("scenarios").size());
        assertEquals(1, exportA.path("plans").size());
    }

    @Test
    void edicaoDeDividaUsaETagENaoPerdeAlteracoes() throws Exception {
        String id = body(call(post("/api/v1/debts"), a, debt("Empréstimo", 50_000, null, 5_000), 201)).path("id").asString();
        var read = call(get("/api/v1/debts/" + id), a, null, 200);
        assertEquals("\"1\"", read.getResponse().getHeader("ETag"));
        call(patch("/api/v1/debts/" + id), a, debt("Sem If-Match", 1, null, 1), 428);
        var first = call(patch("/api/v1/debts/" + id).header("If-Match", "\"1\""), a, debt("Empréstimo corrigido", 48_000, 3.5, 5_000), 200);
        assertEquals("\"2\"", first.getResponse().getHeader("ETag"));
        assertEquals(3.5, body(first).path("monthlyRate").asDouble());
        call(patch("/api/v1/debts/" + id).header("If-Match", "\"1\""), a, debt("Sessão antiga", 1, null, 1), 412);
        JsonNode now = body(call(get("/api/v1/debts/" + id), a, null, 200));
        assertEquals("Empréstimo corrigido", now.path("name").asString());
        assertTrue(now.path("confirmedAt").isNull());
        JsonNode confirmed = body(call(post("/api/v1/debts/" + id + "/confirm-balance"), a, null, 200));
        assertEquals(LocalDate.now().toString(), confirmed.path("confirmedAt").asString());
        assertEquals(3, confirmed.path("version").asLong());
    }

    @Test
    void orcamentoConcorrenteRecebe412() throws Exception {
        String budget = "{\"incomeCents\":300000,\"essentialsCents\":100000,\"reserveCents\":10000,\"payDay\":31}";
        call(put("/api/v1/budget").header("If-None-Match", "*"), a, budget, 200);
        call(put("/api/v1/budget").header("If-None-Match", "*"), a, budget, 412);
        call(put("/api/v1/budget").header("If-Match", "\"1\""), a, budget, 200);
        call(put("/api/v1/budget").header("If-Match", "\"1\""), a, budget, 412);
    }

    @Test
    void pagamentoRepetidoNaoDuplicaEChaveReusadaComOutrosDadosConflita() throws Exception {
        String id = body(call(post("/api/v1/debts"), a, debt("Luz", 20_000, null, 5_000), 201)).path("id").asString();
        String payload = "{\"amountCents\":5000,\"paidOn\":\"" + LocalDate.now() + "\"}";
        String p1 = body(call(post("/api/v1/debts/" + id + "/payments").header("Idempotency-Key", "same"), a, payload, 201)).path("id").asString();
        String p2 = body(call(post("/api/v1/debts/" + id + "/payments").header("Idempotency-Key", "same"), a, payload, 201)).path("id").asString();
        assertEquals(p1, p2);
        call(post("/api/v1/debts/" + id + "/payments").header("Idempotency-Key", "same"), a, "{\"amountCents\":9999,\"paidOn\":\"" + LocalDate.now() + "\"}", 409);
        assertEquals(1, body(call(get("/api/v1/payments"), a, null, 200)).path("items").size());
        String r1 = body(call(post("/api/v1/payments/" + p1 + "/reversal"), a, null, 201)).path("id").asString();
        String r2 = body(call(post("/api/v1/payments/" + p1 + "/reversal"), a, null, 201)).path("id").asString();
        assertEquals(r1, r2);
        // O saldo não é alterado por registros manuais.
        assertEquals(20_000, body(call(get("/api/v1/debts/" + id), a, null, 200)).path("balanceCents").asLong());
    }

    @Test
    void importacaoExigeConsentimentoEImportarDuasVezesNaoDuplica() throws Exception {
        String copy = """
            {"budget":{"incomeCents":420000,"essentialsCents":230000,"reserveCents":25000,"payDay":5},
             "debts":[{"importKey":"local:1","name":"Cartão Nubank","balanceCents":124000,"monthlyRate":12.5,"minimumCents":18000,"dueDay":22,"essentialRisk":false},
                      {"importKey":"local:2","name":"Conta de luz","balanceCents":39000,"monthlyRate":null,"minimumCents":13000,"dueDay":31,"essentialRisk":true}],
             "payments":[{"importKey":"import:local:100","debtImportKey":"local:1","amountCents":18000,"paidOn":"2026-11-02"},
                         {"importKey":"import:local:101","debtImportKey":"local:9","amountCents":100,"paidOn":"2026-11-02"}]}
            """;
        call(post("/api/v1/data/import"), a, copy, 403);
        JsonNode preview = body(call(post("/api/v1/data/import/preview"), a, copy, 200));
        assertEquals(2, preview.path("debtsCreated").asInt());
        assertEquals(1, preview.path("paymentsCreated").asInt());
        assertEquals(1, preview.path("paymentsWithoutDebt").asInt());
        assertFalse(preview.path("applied").asBoolean());
        assertEquals(0, body(call(get("/api/v1/debts"), a, null, 200)).size(), "a pré-visualização não grava");

        call(post("/api/v1/consents"), a, "{\"purpose\":\"DATA_SYNC\",\"termsVersion\":\"2026-11-25\"}", 201);
        JsonNode first = body(call(post("/api/v1/data/import"), a, copy, 200));
        assertEquals(2, first.path("debtsCreated").asInt());
        assertEquals("criado", first.path("budget").asString());
        JsonNode second = body(call(post("/api/v1/data/import"), a, copy, 200));
        assertEquals(0, second.path("debtsCreated").asInt());
        assertEquals(2, second.path("debtsExisting").asInt());
        assertEquals(0, second.path("paymentsCreated").asInt());
        assertEquals(1, second.path("paymentsExisting").asInt());
        assertEquals(2, body(call(get("/api/v1/debts"), a, null, 200)).size());
        assertEquals(1, body(call(get("/api/v1/payments"), a, null, 200)).path("items").size());

        // A exportação da conta pode ser reimportada sem duplicar (importKey = id ou chave original).
        JsonNode export = body(call(get("/api/v1/data/export"), a, null, 200));
        StringBuilder debts = new StringBuilder();
        for (JsonNode d : export.path("debts")) {
            if (!debts.isEmpty()) debts.append(',');
            debts.append("{\"importKey\":\"").append(d.path("import_key").asString()).append("\",\"name\":\"").append(d.path("name").asString())
                .append("\",\"balanceCents\":").append(d.path("balance_cents").asLong()).append(",\"minimumCents\":").append(d.path("minimum_cents").asLong()).append('}');
        }
        JsonNode again = body(call(post("/api/v1/data/import"), a, "{\"debts\":[" + debts + "],\"payments\":[]}", 200));
        assertEquals(0, again.path("debtsCreated").asInt());

        // Revogar impede novas importações.
        String consentId = body(call(get("/api/v1/consents"), a, null, 200)).get(0).path("id").asString();
        call(delete("/api/v1/consents/" + consentId), a, null, 204);
        call(post("/api/v1/data/import"), a, copy, 403);
    }

    @Test
    void planosGravadosTemVersaoCrescenteECalculoDoServidor() throws Exception {
        call(post("/api/v1/debts"), a, debt("Única", 100_000, 0.0, 10_000), 201);
        JsonNode v1 = body(call(post("/api/v1/plans"), a, "{\"method\":\"snow\",\"budgetCents\":10000}", 201));
        JsonNode v2 = body(call(post("/api/v1/plans"), a, "{\"method\":\"avalanche\",\"budgetCents\":20000,\"unknownRate\":5}", 201));
        assertEquals(1, v1.path("version").asLong());
        assertEquals(10, v1.path("result").path("months").asInt());
        assertEquals(2, v2.path("version").asLong());
        assertEquals(5, v2.path("result").path("months").asInt());
        JsonNode current = body(call(get("/api/v1/plans/current"), a, null, 200));
        assertEquals(2, current.path("version").asLong());
        assertEquals("avalanche", current.path("method").asString());
        assertEquals(5.0, current.path("unknownRate").asDouble());
        assertEquals("3.0.0", current.path("engineVersion").asString());
    }

    @Test
    void cenariosSalvosNaoAlteramOrcamentoNemDividas() throws Exception {
        call(post("/api/v1/debts"), a, debt("Única", 100_000, 0.0, 10_000), 201);
        JsonNode s = body(call(post("/api/v1/scenarios"), a, """
            {"name":"Bico de 3 meses","method":"snow","budgetCents":10000,"adjustments":[{"from":1,"to":3,"amountCents":10000}]}""", 201));
        assertEquals(7, s.path("result").path("months").asInt());
        call(get("/api/v1/budget"), a, null, 404);
        assertEquals(100_000, body(call(get("/api/v1/debts"), a, null, 200)).get(0).path("balanceCents").asLong());
        call(delete("/api/v1/scenarios/" + s.path("id").asString()), a, null, 204);
        assertEquals(0, body(call(get("/api/v1/scenarios"), a, null, 200)).size());
    }

    @Test
    void excluirDadosApagaTudoMasMantemAuditoriaSemDadosFinanceiros() throws Exception {
        String id = body(call(post("/api/v1/debts"), a, debt("Cartão", 10_000, 5.0, 1_000), 201)).path("id").asString();
        call(post("/api/v1/debts/" + id + "/payments").header("Idempotency-Key", "x"), a, "{\"amountCents\":1000,\"paidOn\":\"" + LocalDate.now() + "\"}", 201);
        String ownerId = body(call(get("/api/v1/me"), a, null, 200)).path("id").asString();
        call(delete("/api/v1/data"), a, "{\"confirmation\":\"sim\"}", 400);
        call(delete("/api/v1/data"), a, "{\"confirmation\":\"APAGAR MEUS DADOS\"}", 204);
        assertEquals(0, db.queryForObject("SELECT count(*) FROM debt WHERE owner_id = ?::uuid", Integer.class, ownerId));
        assertEquals(0, db.queryForObject("SELECT count(*) FROM payment WHERE owner_id = ?::uuid", Integer.class, ownerId));
        assertEquals(0, db.queryForObject("SELECT count(*) FROM app_user WHERE id = ?::uuid", Integer.class, ownerId));
        assertTrue(db.queryForObject("SELECT count(*) FROM audit_event WHERE actor_id = ?::uuid AND action = 'data.erase'", Integer.class, ownerId) == 1);
        var columns = db.queryForList("SELECT column_name FROM information_schema.columns WHERE table_name = 'audit_event'", String.class);
        assertFalse(columns.stream().anyMatch(c -> c.contains("cents") || c.contains("payload") || c.contains("token")));
        // Novo acesso começa uma conta vazia.
        assertEquals(0, body(call(get("/api/v1/debts"), a, null, 200)).size());
    }

    @Test
    void semProvedorConfiguradoNadaPodeSerConectado() throws Exception {
        JsonNode v = body(call(get("/api/v1/connections"), a, null, 200));
        assertEquals(0, v.path("providers").size());
        assertEquals(0, v.path("connections").size());
        assertTrue(v.path("note").asString().contains("Nenhum provedor"));
        call(post("/api/v1/connections/consent"), a, "{\"provider\":\"qualquer\",\"institution\":\"Banco X\"}", 503);
        call(post("/api/v1/webhooks/qualquer").header("X-Signature", "x"), null, "{}", 404);
    }

    @Test
    void explicacaoUsaSoNumerosDoMotorEDizQueIaNaoEstaDisponivel() throws Exception {
        call(post("/api/v1/debts"), a, debt("Cartão", 100_000, 10.0, 5_000), 201);
        call(post("/api/v1/debts"), a, """
            {"creditor":"Luz","name":"Luz","balanceCents":30000,"monthlyRate":null,"minimumCents":10000,"dueDay":5,"essentialRisk":true}""", 201);
        JsonNode e = body(call(post("/api/v1/explanations"), a, "{\"method\":\"avalanche\",\"budgetCents\":12000}", 200));
        assertEquals("deterministic", e.path("source").asString());
        assertFalse(e.path("assistant").path("available").asBoolean());
        assertEquals("Luz", e.path("steps").get(0).path("name").asString(), "essencial vem primeiro");
        assertTrue(e.path("steps").get(0).path("reason").asString().contains("essencial"));
        String all = e.toString();
        assertTrue(all.contains("sem taxa informada"));
        assertTrue(all.contains("Os juros de Cartão"), "juros de R$ 100,00 passam da parcela de R$ 50,00");
        var plan = body(call(post("/api/v1/plans/preview"), a, """
            {"debts":[{"id":1,"name":"Cartão","balanceCents":100000,"rate":10,"minimumCents":5000,"essential":false},
                      {"id":2,"name":"Luz","balanceCents":30000,"rate":null,"minimumCents":10000,"essential":true}],
             "budgetCents":12000,"method":"avalanche"}""", 200));
        assertEquals(plan.path("interestCents").asLong(), e.path("facts").get(2).path("valueCents").asLong(), "juros citados = motor");
    }

    @Test
    void comparacaoDeAcordoEValidacaoPadronizada() throws Exception {
        JsonNode c = body(call(post("/api/v1/offers/compare"), a, """
            {"debts":[{"id":1,"name":"A","balanceCents":100000,"rate":10,"minimumCents":10000,"essential":false},
                      {"id":2,"name":"B","balanceCents":50000,"rate":0,"minimumCents":5000,"essential":false}],
             "debtId":1,"budgetCents":40000,"method":"snow","entryCents":10000,"parcelCents":6000,"installments":10,"cashCents":60000}""", 200));
        assertTrue(c.path("installment").path("costCents").asLong() < c.path("base").path("costCents").asLong());
        JsonNode bad = body(call(post("/api/v1/plans/preview"), a, "{\"debts\":[],\"budgetCents\":-1}", 400));
        assertEquals("VALIDATION_ERROR", bad.path("code").asString());
        assertTrue(bad.path("field_errors").has("budgetCents"));
    }
}
