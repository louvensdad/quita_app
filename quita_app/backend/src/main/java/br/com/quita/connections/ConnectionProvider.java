package br.com.quita.connections;

import java.time.Instant;
import java.util.UUID;

/**
 * Adaptador de um provedor de dados financeiros (ex.: agregador de Open Finance).
 * Nenhuma implementação de produção acompanha este pacote: exige contrato, credenciais e ambiente do provedor.
 * O Quita nunca recebe nem guarda senha bancária; o consentimento acontece no ambiente do provedor.
 */
public interface ConnectionProvider {
    /** Identificador estável usado na URL do webhook, ex.: "pluggy". */
    String id();

    /** Nome exibido e ambiente declarado (ex.: "sandbox"), para a tela nunca confundir teste com produção. */
    String displayName();
    String environment();

    /** Inicia o consentimento no provedor e devolve para onde mandar a pessoa. Não conecta nada sozinho. */
    ConsentStart startConsent(UUID connectionId, String institution);

    /** Pede ao provedor para parar novas coletas. */
    void revoke(String externalRef);

    /** Valida a autenticidade do corpo recebido (assinatura). Falso = rejeitar. */
    boolean verifySignature(byte[] body, String signatureHeader);

    /** Interpreta um evento já autenticado. */
    ProviderEvent parse(byte[] body);

    record ConsentStart(String externalRef, String redirectUrl, Instant expiresAt) { }

    /** status: um dos estados de {@link ConnectionStatus}; occurredAt protege contra eventos antigos repetidos. */
    record ProviderEvent(String eventId, String externalRef, ConnectionStatus status, Instant occurredAt, Instant consentExpiresAt, String error) { }
}
