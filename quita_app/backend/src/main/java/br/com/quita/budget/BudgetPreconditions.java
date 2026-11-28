package br.com.quita.budget;

import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

final class BudgetPreconditions {
    private BudgetPreconditions() { }

    static Long expectedVersion(String ifMatch, String ifNoneMatch) {
        if (ifMatch != null && ifNoneMatch != null)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Use If-Match ou If-None-Match");
        if (ifMatch == null) {
            if (!"*".equals(ifNoneMatch))
                throw new ResponseStatusException(HttpStatus.PRECONDITION_REQUIRED, "Use If-None-Match: * para criar ou If-Match com a versão lida.");
            return null;
        }
        try {
            String value = ifMatch.trim();
            if (value.length() < 3 || value.charAt(0) != '"' || value.charAt(value.length()-1) != '"') throw new NumberFormatException();
            long version = Long.parseLong(value.substring(1, value.length()-1));
            if (version < 1) throw new NumberFormatException();
            return version;
        } catch (NumberFormatException ex) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "If-Match deve conter a versão ETag lida.");
        }
    }
}
