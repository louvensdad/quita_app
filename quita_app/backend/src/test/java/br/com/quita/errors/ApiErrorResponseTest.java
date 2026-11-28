package br.com.quita.errors;

import static org.junit.jupiter.api.Assertions.assertTrue;
import java.util.Map;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;

class ApiErrorResponseTest {
    @Test
    void emitsContractFieldNames() throws Exception {
        var response = new ApiErrorResponse("VALIDATION_ERROR", "Revise os campos.",
            Map.of("amountCents", "Valor inválido."), "c0rr-id", false);
        String json = new ObjectMapper().writeValueAsString(response);
        assertTrue(json.contains("\"field_errors\""));
        assertTrue(json.contains("\"correlation_id\""));
    }
}
