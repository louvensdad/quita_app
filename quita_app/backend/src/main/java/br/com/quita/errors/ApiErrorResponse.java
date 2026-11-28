package br.com.quita.errors;

import com.fasterxml.jackson.annotation.JsonProperty;
import java.util.Map;

public record ApiErrorResponse(String code, String message,
    @JsonProperty("field_errors") Map<String, String> fieldErrors,
    @JsonProperty("correlation_id") String correlationId,
    boolean retryable) { }
