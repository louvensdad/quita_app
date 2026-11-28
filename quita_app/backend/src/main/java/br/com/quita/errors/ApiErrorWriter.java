package br.com.quita.errors;

import tools.jackson.databind.ObjectMapper;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.Map;
import java.util.UUID;
import org.slf4j.MDC;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;

@Component
public class ApiErrorWriter {
    private final ObjectMapper mapper;
    public ApiErrorWriter(ObjectMapper mapper) { this.mapper = mapper; }

    public void write(HttpServletRequest request, HttpServletResponse response, int status,
        String code, String message, Map<String, String> fields, boolean retryable) throws IOException {
        String correlationId = MDC.get(CorrelationIdFilter.MDC_KEY);
        if (correlationId == null) correlationId = UUID.randomUUID().toString();
        response.setStatus(status);
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setHeader(CorrelationIdFilter.HEADER, correlationId);
        mapper.writeValue(response.getOutputStream(), new ApiErrorResponse(code, message, fields, correlationId, retryable));
    }

    public void unauthorized(HttpServletRequest req, HttpServletResponse res, org.springframework.security.core.AuthenticationException ex) throws IOException {
        write(req, res, HttpStatus.UNAUTHORIZED.value(), "UNAUTHORIZED", "Autenticação necessária ou inválida.", Map.of(), false);
    }
    public void forbidden(HttpServletRequest req, HttpServletResponse res, org.springframework.security.access.AccessDeniedException ex) throws IOException {
        write(req, res, HttpStatus.FORBIDDEN.value(), "FORBIDDEN", "Acesso não permitido.", Map.of(), false);
    }
}
