package br.com.quita.budget;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

class BudgetPreconditionsTest {
    @Test void createUsesIfNoneMatchStar() {
        assertNull(BudgetPreconditions.expectedVersion(null, "*"));
    }
    @Test void updateUsesQuotedVersionFromEtag() {
        assertEquals(4L, BudgetPreconditions.expectedVersion("\"4\"", null));
    }
    @Test void missingPreconditionIsRejected() {
        ResponseStatusException ex = assertThrows(ResponseStatusException.class,
            () -> BudgetPreconditions.expectedVersion(null, null));
        assertEquals(428, ex.getStatusCode().value());
    }
    @Test void weakAndMalformedTagsAreRejected() {
        assertThrows(ResponseStatusException.class, () -> BudgetPreconditions.expectedVersion("W/\"4\"", null));
        assertThrows(ResponseStatusException.class, () -> BudgetPreconditions.expectedVersion("4", null));
    }
    @Test void conflictingPreconditionHeadersAreRejected() {
        ResponseStatusException ex = assertThrows(ResponseStatusException.class,
            () -> BudgetPreconditions.expectedVersion("\"2\"", "*"));
        assertEquals(400, ex.getStatusCode().value());
    }
}
