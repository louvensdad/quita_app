package br.com.quita.explanations;

import br.com.quita.identity.CurrentUserService;
import br.com.quita.plans.AccountInputs;
import br.com.quita.plans.PlanEngine;
import br.com.quita.plans.PlanRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.text.NumberFormat;
import java.util.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;

/**
 * Explica um resultado calculado com as dívidas da conta. Todo número citado sai do motor nesta mesma chamada.
 * Sem assistente de IA configurado, a resposta diz isso; nunca há texto inventado.
 */
@RestController
@RequestMapping("/api/v1/explanations")
public class ExplanationController {
    private final CurrentUserService users;
    private final PlanEngine engine;
    private final AccountInputs inputs;
    public ExplanationController(CurrentUserService users, PlanEngine engine, AccountInputs inputs) { this.users = users; this.engine = engine; this.inputs = inputs; }

    public record ExplanationRequest(@NotNull @Pattern(regexp = "snow|avalanche") String method, @NotNull @PositiveOrZero Long budgetCents) { }
    public record Step(int position, UUID debtId, String name, String reason, Integer payoffMonth) { }
    public record Fact(String label, long valueCents) { }
    public record Assistant(boolean available, String reason) { }
    public record Explanation(String source, String engineVersion, String summary, List<Step> steps, List<Fact> facts, List<String> warnings, List<String> limits, Assistant assistant) { }

    @PostMapping
    public Explanation explain(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody ExplanationRequest in) {
        var snap = inputs.activeDebts(users.resolve(jwt));
        var debts = snap.debts();
        var result = engine.simulate(new PlanRequest(debts, in.budgetCents(), in.method(), null, null, null));
        NumberFormat brl = NumberFormat.getCurrencyInstance(Locale.of("pt", "BR"));
        List<Step> steps = new ArrayList<>();
        List<Long> order = engine.order(debts, in.method(), null);
        for (int i = 0; i < order.size(); i++) {
            long id = order.get(i);
            var d = debts.get((int) id - 1);
            String reason = d.essential() ? "Você marcou como risco ao essencial. Essa marcação vem antes de qualquer estratégia."
                : "snow".equals(in.method()) ? "Na bola de neve, entra pelo saldo: " + brl.format(d.balanceCents() / 100.0) + "."
                : d.rate() == null ? "Taxa não informada: na avalanche ela conta como 0%, então fica por último até você informar."
                : "Na avalanche, entra pela taxa: " + String.format(Locale.of("pt", "BR"), "%.2f", d.rate()) + "% ao mês.";
            Integer month = result.events().stream().filter(e -> e.id() == id).map(e -> e.month()).findFirst().orElse(null);
            steps.add(new Step(i + 1, snap.debtIds().get((int) id - 1), d.name(), reason, month));
        }
        long mins = debts.stream().mapToLong(d -> Math.min(d.minimumCents(), d.balanceCents())).sum();
        List<String> warnings = new ArrayList<>();
        long unknown = debts.stream().filter(d -> d.rate() == null && d.balanceCents() > 0).count();
        if (unknown > 0) warnings.add(unknown + (unknown == 1 ? " dívida sem taxa informada: a previsão é otimista." : " dívidas sem taxa informada: a previsão é otimista."));
        if (in.budgetCents() < mins) warnings.add("O valor mensal de " + brl.format(in.budgetCents() / 100.0) + " não cobre as parcelas, que somam " + brl.format(mins / 100.0) + ".");
        for (var g : engine.diagnose(debts, null)) {
            var d = debts.get((int) g.id() - 1);
            if (g.rateKnown() && d.minimumCents() > 0 && !g.minimumCoversInterest())
                warnings.add("Os juros de " + d.name() + " (" + brl.format(g.monthlyInterestCents() / 100.0) + " por mês) passam da parcela de " + brl.format(d.minimumCents() / 100.0) + ".");
        }
        if (!result.ok() && !debts.isEmpty()) warnings.add("Com esses valores, o plano não termina em até " + result.horizon() + " meses.");
        String summary = debts.isEmpty() ? "Não há dívidas em andamento para explicar."
            : result.ok() ? "Com " + brl.format(in.budgetCents() / 100.0) + " por mês, a estimativa é quitar em " + result.months() + (result.months() == 1 ? " mês" : " meses") + ", com " + brl.format(result.interestCents() / 100.0) + " de juros."
            : "Com " + brl.format(in.budgetCents() / 100.0) + " por mês, não há previsão de quitação.";
        return new Explanation("deterministic", result.engine(), summary, steps,
            List.of(new Fact("Valor mensal", in.budgetCents()), new Fact("Parcelas somadas", mins), new Fact("Juros estimados", result.interestCents()), new Fact("Total pago estimado", result.totalPaidCents())),
            warnings,
            List.of("Não inclui multas, seguros, impostos, CET nem contagem por dia.", "As parcelas de todas as dívidas são pagas antes do valor extra."),
            new Assistant(false, "Assistente de IA não configurado neste ambiente. Esta explicação vem só das regras do cálculo."));
    }

}
