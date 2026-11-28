package br.com.quita.common;

import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

/** Controle de concorrência otimista por ETag com a versão do recurso. */
public final class Preconditions {
    private Preconditions() { }

    public static long requiredVersion(String ifMatch) {
        if (ifMatch == null || ifMatch.isBlank())
            throw new ResponseStatusException(HttpStatus.PRECONDITION_REQUIRED, "Envie If-Match com a versão lida.");
        String value = ifMatch.trim();
        try {
            if (value.length() < 3 || value.charAt(0) != '"' || value.charAt(value.length() - 1) != '"') throw new NumberFormatException();
            long version = Long.parseLong(value.substring(1, value.length() - 1));
            if (version < 1) throw new NumberFormatException();
            return version;
        } catch (NumberFormatException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "If-Match deve conter a versão ETag lida.");
        }
    }

    public static String etag(long version) { return "\"" + version + "\""; }
}
