package br.com.quita.errors;

import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.server.ResponseStatusException;

@RestControllerAdvice
public class ApiExceptionHandler {
    private static final org.slf4j.Logger log = org.slf4j.LoggerFactory.getLogger(ApiExceptionHandler.class);

    @ExceptionHandler(ResponseStatusException.class)
    ResponseEntity<ApiErrorResponse> status(ResponseStatusException ex) {
        int status = ex.getStatusCode().value();
        String code = switch (status) {
            case 400 -> "BAD_REQUEST";
            case 401 -> "UNAUTHORIZED";
            case 403 -> "FORBIDDEN";
            case 404 -> "NOT_FOUND";
            case 409 -> "CONFLICT";
            case 429 -> "RATE_LIMITED";
            default -> status >= 500 ? "INTERNAL_ERROR" : "REQUEST_REJECTED";
        };
        String message = ex.getReason() == null ? "A solicitação não pôde ser concluída." : ex.getReason();
        return ResponseEntity.status(status).body(error(code, message, Map.of(), status >= 500 || status == 429));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    ResponseEntity<ApiErrorResponse> validation(MethodArgumentNotValidException ex) {
        Map<String, String> fields = new LinkedHashMap<>();
        ex.getBindingResult().getFieldErrors().forEach(e -> fields.putIfAbsent(e.getField(), "Valor inválido."));
        return ResponseEntity.badRequest().body(error("VALIDATION_ERROR", "Revise os campos informados.", fields, false));
    }

    @ExceptionHandler({org.springframework.http.converter.HttpMessageNotReadableException.class,
        org.springframework.web.method.annotation.MethodArgumentTypeMismatchException.class,
        org.springframework.web.bind.MissingRequestHeaderException.class})
    ResponseEntity<ApiErrorResponse> unreadable(Exception ex) {
        return ResponseEntity.badRequest().body(error("BAD_REQUEST", "O corpo ou os parâmetros da requisição estão em formato inválido.", Map.of(), false));
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<ApiErrorResponse> unexpected(Exception ex) {
        // Registra só o tipo e a pilha; o corpo da requisição (dados financeiros) nunca vai para o log.
        log.error("Erro inesperado [correlation_id={}]", org.slf4j.MDC.get(CorrelationIdFilter.MDC_KEY), ex);
        return ResponseEntity.internalServerError().body(error("INTERNAL_ERROR",
            "Ocorreu um erro ao processar a solicitação.", Map.of(), true));
    }

    private ApiErrorResponse error(String code, String message, Map<String, String> fields, boolean retryable) {
        String id = org.slf4j.MDC.get(CorrelationIdFilter.MDC_KEY);
        if (id == null) id = java.util.UUID.randomUUID().toString();
        return new ApiErrorResponse(code, message, fields, id, retryable);
    }
}
