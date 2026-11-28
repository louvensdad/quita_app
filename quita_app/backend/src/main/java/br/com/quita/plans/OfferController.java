package br.com.quita.plans;

import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

/** Compara uma proposta recebida com o plano atual. Não envia nem aceita a proposta. */
@RestController
@RequestMapping("/api/v1/offers")
public class OfferController {
    private final PlanEngine engine;
    public OfferController(PlanEngine engine) { this.engine = engine; }

    @PostMapping("/compare")
    public OfferComparison compare(@Valid @RequestBody OfferRequest request) { return engine.compareAgreement(request); }
}
