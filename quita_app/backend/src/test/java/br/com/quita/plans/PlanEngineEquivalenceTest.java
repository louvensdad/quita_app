package br.com.quita.plans;

import static org.junit.jupiter.api.Assertions.*;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;
import java.util.*;
import org.junit.jupiter.api.Test;

/**
 * Equivalência com o motor de referência (engine.js). Fixture gerada por
 * tests/tools/gerar-equivalencia.cjs com semente fixa; regenere se o motor de referência mudar.
 */
class PlanEngineEquivalenceTest {
    @Test
    void reproduzOsResultadosDoMotorDeReferencia() throws Exception {
        var mapper = JsonMapper.builder().build();
        JsonNode cases;
        try (var in = getClass().getResourceAsStream("/engine-equivalence.json")) { cases = mapper.readTree(in); }
        var engine = new PlanEngine();
        assertEquals(300, cases.size());
        int index = 0;
        for (JsonNode c : cases) {
            var req = mapper.treeToValue(c.get("request"), PlanRequest.class);
            var r = engine.simulate(req);
            var x = c.get("expected");
            String where = "caso " + index++;
            assertEquals(x.get("months").asInt(), r.months(), where);
            assertEquals(x.get("interestCents").asLong(), r.interestCents(), where);
            assertEquals(x.get("totalPaidCents").asLong(), r.totalPaidCents(), where);
            assertEquals(x.get("ok").asBoolean(), r.ok(), where);
            List<Long> assumed = new ArrayList<>();
            x.get("assumed").forEach(n -> assumed.add(n.asLong()));
            assertEquals(assumed, r.assumed(), where);
            List<List<Long>> events = new ArrayList<>();
            x.get("events").forEach(n -> events.add(List.of(n.get(0).asLong(), n.get(1).asLong())));
            assertEquals(events, r.events().stream().map(e -> List.of(e.id(), (long) e.month())).toList(), where);
            if (x.get("firstMonth").isNull()) assertNull(r.firstMonth(), where);
            else {
                List<List<Long>> fm = new ArrayList<>();
                x.get("firstMonth").forEach(n -> fm.add(List.of(n.get(0).asLong(), n.get(1).asLong())));
                assertEquals(fm, r.firstMonth().payments().stream().map(p -> List.of(p.id(), p.amountCents())).toList(), where);
            }
        }
    }
}
