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

/** Ajuste de saldo contra PostgreSQL real: atualiza a dívida, fica no histórico próprio e não vira pagamento. */
@SpringBootTest(properties = "spring.security.oauth2.resourceserver.jwt.issuer-uri=http://127.0.0.1:9/issuer-de-teste")
@Testcontainers
class BalanceAdjustmentIntegrationTest {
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
        a = "ajuste-a-" + UUID.randomUUID();
        b = "ajuste-b-" + UUID.randomUUID();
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

    String newDebt(String subject, long balance) throws Exception {
        return body(call(post("/api/v1/debts"), subject, """
            {"creditor":"Banco","name":"Cartão","balanceCents":%d,"monthlyRate":8.0,"minimumCents":10000,"dueDay":10,"essentialRisk":false}
            """.formatted(balance), 201)).path("id").asString();
    }
    MockHttpServletRequestBuilder adjust(String debtId, String version, String key) {
        var req = post("/api/v1/debts/" + debtId + "/balance-adjustments").header("Idempotency-Key", key);
        return version == null ? req : req.header("If-Match", version);
    }

    @Test
    void ajusteAtualizaSaldoConfirmaHojeEFicaForaDosPagamentos() throws Exception {
        String id = newDebt(a, 124_000);
        var r = call(adjust(id, "\"1\"", "aj-1"), a, "{\"newBalanceCents\":130000}", 201);
        JsonNode out = body(r);
        assertEquals("\"2\"", r.getResponse().getHeader("ETag"));
        assertEquals(124_000, out.path("adjustment").path("previousCents").asLong());
        assertEquals(130_000, out.path("adjustment").path("newCents").asLong());
        assertEquals(6_000, out.path("adjustment").path("deltaCents").asLong());
        assertEquals(130_000, out.path("debt").path("balanceCents").asLong());
        assertEquals(LocalDate.now().toString(), out.path("debt").path("confirmedAt").asString());
        assertEquals(2, out.path("debt").path("version").asLong());

        JsonNode list = body(call(get("/api/v1/balance-adjustments"), a, null, 200));
        assertEquals(1, list.size());
        assertEquals(id, list.get(0).path("debtId").asString());
        assertEquals(0, body(call(get("/api/v1/payments"), a, null, 200)).path("items").size(), "ajuste não é pagamento");
    }

    @Test
    void repetirAMesmaChamadaNaoDuplicaEChaveReusadaComOutroValorConflita() throws Exception {
        String id = newDebt(a, 50_000);
        String first = body(call(adjust(id, "\"1\"", "aj-r"), a, "{\"newBalanceCents\":45000}", 201)).path("adjustment").path("id").asString();
        // A resposta se perdeu e o cliente repete com a versão que tinha: devolve o mesmo ajuste, sem 412.
        JsonNode again = body(call(adjust(id, "\"1\"", "aj-r"), a, "{\"newBalanceCents\":45000}", 200));
        assertEquals(first, again.path("adjustment").path("id").asString());
        assertEquals(2, again.path("debt").path("version").asLong());
        call(adjust(id, "\"2\"", "aj-r"), a, "{\"newBalanceCents\":40000}", 409);
        assertEquals(1, db.queryForObject("SELECT count(*) FROM balance_adjustment WHERE debt_id = ?::uuid", Integer.class, id));
        assertEquals(45_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, id));
    }

    @Test
    void exigeVersaoAtualESaldoDiferenteENaoGravaNadaQuandoRecusa() throws Exception {
        String id = newDebt(a, 80_000);
        call(adjust(id, null, "aj-sem-versao"), a, "{\"newBalanceCents\":70000}", 428);
        call(adjust(id, "\"1\"", "aj-v1"), a, "{\"newBalanceCents\":70000}", 201);
        call(adjust(id, "\"1\"", "aj-velha"), a, "{\"newBalanceCents\":60000}", 412);
        call(adjust(id, "\"2\"", "aj-igual"), a, "{\"newBalanceCents\":70000}", 400);
        call(adjust(id, "\"2\"", "aj-negativo"), a, "{\"newBalanceCents\":-1}", 400);
        call(adjust(id, "\"2\"", "aj-vazio"), a, "{}", 400);
        assertEquals(1, db.queryForObject("SELECT count(*) FROM balance_adjustment WHERE debt_id = ?::uuid", Integer.class, id));
        assertEquals(70_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, id));
    }

    @Test
    void outroUsuarioNaoAjustaNemVeOsAjustes() throws Exception {
        String id = newDebt(a, 30_000);
        call(adjust(id, "\"1\"", "aj-a"), a, "{\"newBalanceCents\":31000}", 201);
        call(adjust(id, "\"2\"", "aj-b"), b, "{\"newBalanceCents\":1}", 404);
        assertEquals(0, body(call(get("/api/v1/balance-adjustments"), b, null, 200)).size());
        assertEquals(31_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, id));
    }

    @Test
    void dividaArquivadaNaoAceitaAjuste() throws Exception {
        String id = newDebt(a, 20_000);
        call(delete("/api/v1/debts/" + id), a, null, 204);
        call(adjust(id, "\"2\"", "aj-arquivada"), a, "{\"newBalanceCents\":10000}", 404);
    }

    String adjustId(String debtId, String version, String key, long cents) throws Exception {
        return body(call(adjust(debtId, version, key), a, "{\"newBalanceCents\":" + cents + "}", 201)).path("adjustment").path("id").asString();
    }

    @Test
    void desfazerVoltaAoSaldoEAConfirmacaoDeAntesEERepetivel() throws Exception {
        String id = newDebt(a, 60_000);
        assertNull(body(call(get("/api/v1/debts/" + id), a, null, 200)).path("confirmedAt").asString(null));
        String adj = adjustId(id, "\"1\"", "aj-desfazer", 66_000);
        var r = call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), a, null, 201);
        JsonNode out = body(r);
        assertEquals("\"3\"", r.getResponse().getHeader("ETag"));
        assertEquals(60_000, out.path("debt").path("balanceCents").asLong());
        assertTrue(out.path("debt").path("confirmedAt").isNull(), "a dívida nunca tinha sido confirmada: volta a não ter confirmação");
        assertEquals("REVERSAL", out.path("adjustment").path("source").asString());
        assertEquals(adj, out.path("adjustment").path("reversesId").asString());
        assertEquals(-6_000, out.path("adjustment").path("deltaCents").asLong());
        String reversal = out.path("adjustment").path("id").asString();
        JsonNode again = body(call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), a, null, 200));
        assertEquals(reversal, again.path("adjustment").path("id").asString(), "repetir devolve a mesma reversão");
        assertEquals(60_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, id));
        JsonNode list = body(call(get("/api/v1/balance-adjustments"), a, null, 200));
        assertEquals(2, list.size());
        assertEquals("REVERSED", list.get(1).path("status").asString());
        assertEquals(reversal, list.get(1).path("reversedById").asString());
        call(post("/api/v1/balance-adjustments/" + reversal + "/reversal"), a, null, 409);
        assertEquals(0, body(call(get("/api/v1/payments"), a, null, 200)).path("items").size());
    }

    @Test
    void desfazerRestauraConfirmacaoAnteriorQuandoExistia() throws Exception {
        String id = newDebt(a, 40_000);
        db.update("UPDATE debt SET confirmed_at = DATE '2026-01-15' WHERE id = ?::uuid", id);
        String adj = adjustId(id, "\"1\"", "aj-conf", 42_000);
        assertEquals(LocalDate.now().toString(), body(call(get("/api/v1/debts/" + id), a, null, 200)).path("confirmedAt").asString());
        JsonNode out = body(call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), a, null, 201));
        assertEquals("2026-01-15", out.path("debt").path("confirmedAt").asString());
    }

    @Test
    void naoDesfazAjusteAntigoNemQuandoOSaldoMudouDepois() throws Exception {
        String id = newDebt(a, 10_000);
        String first = adjustId(id, "\"1\"", "aj-1o", 11_000);
        String second = adjustId(id, "\"2\"", "aj-2o", 12_000);
        call(post("/api/v1/balance-adjustments/" + first + "/reversal"), a, null, 409);
        // Desfeito o mais recente, o anterior volta a poder ser desfeito.
        call(post("/api/v1/balance-adjustments/" + second + "/reversal"), a, null, 201);
        call(post("/api/v1/balance-adjustments/" + first + "/reversal"), a, null, 201);
        assertEquals(10_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, id));

        String other = newDebt(a, 20_000);
        String adj = adjustId(other, "\"1\"", "aj-editado", 21_000);
        call(patch("/api/v1/debts/" + other).header("If-Match", "\"2\""), a, """
            {"creditor":"Banco","name":"Cartão","balanceCents":25000,"monthlyRate":8.0,"minimumCents":10000,"dueDay":10,"essentialRisk":false}""", 200);
        call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), a, null, 409);
        assertEquals(25_000L, db.queryForObject("SELECT balance_cents FROM debt WHERE id = ?::uuid", Long.class, other));
    }

    @Test
    void desfazerRecusaDividaArquivadaEOutroUsuario() throws Exception {
        String id = newDebt(a, 15_000);
        String adj = adjustId(id, "\"1\"", "aj-iso", 16_000);
        call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), b, null, 404);
        call(delete("/api/v1/debts/" + id), a, null, 204);
        call(post("/api/v1/balance-adjustments/" + adj + "/reversal"), a, null, 409);
        call(adjust(id, "\"1\"", "reversal:forjada"), a, "{\"newBalanceCents\":1}", 400);
    }

    @Test
    void exportacaoTrazOsAjustesEExclusaoApagaTudo() throws Exception {
        String id = newDebt(a, 90_000);
        call(adjust(id, "\"1\"", "aj-lgpd"), a, "{\"newBalanceCents\":95000}", 201);
        JsonNode export = body(call(get("/api/v1/data/export"), a, null, 200));
        assertEquals(1, export.path("balanceAdjustments").size());
        assertEquals(95_000, export.path("balanceAdjustments").get(0).path("new_cents").asLong());
        String owner = body(call(get("/api/v1/me"), a, null, 200)).path("id").asString();
        call(delete("/api/v1/data"), a, "{\"confirmation\":\"APAGAR MEUS DADOS\"}", 204);
        assertEquals(0, db.queryForObject("SELECT count(*) FROM balance_adjustment WHERE owner_id = ?::uuid", Integer.class, owner));
    }
}
