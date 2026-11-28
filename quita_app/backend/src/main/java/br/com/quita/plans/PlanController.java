package br.com.quita.plans;

import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/plans")
public class PlanController {
    private final PlanEngine engine;
    public PlanController(PlanEngine engine) { this.engine = engine; }

    @PostMapping("/preview")
    public PlanResponse preview(@Valid @RequestBody PlanRequest request) { return engine.simulate(request); }

    @PostMapping("/allocate-tight")
    public AllocationResponse allocateTight(@Valid @RequestBody AllocationRequest request) {
        return engine.allocateTight(request.debts(), request.availableCents(), request.unknownRate());
    }

    @PostMapping("/implied-rate")
    public RateResponse impliedRate(@Valid @RequestBody RateRequest request) {
        return new RateResponse(engine.impliedRate(request.presentValueCents(), request.paymentCents(), request.installments()));
    }

    @PostMapping("/diagnose")
    public java.util.List<DiagnosisRow> diagnose(@Valid @RequestBody DiagnoseRequest request) {
        return engine.diagnose(request.debts(), request.unknownRate());
    }

    public record DiagnoseRequest(@jakarta.validation.constraints.NotNull @Valid java.util.List<PlanRequest.DebtInput> debts,
        @jakarta.validation.constraints.PositiveOrZero Double unknownRate) { }

    public record RateResponse(Double monthlyRatePercent) { }
}
