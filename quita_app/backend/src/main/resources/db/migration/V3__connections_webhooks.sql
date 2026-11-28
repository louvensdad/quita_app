-- Conexões com provedores (Open Finance). Estados reais; "conectado" só chega por evento autenticado do provedor.
CREATE TABLE connection (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    provider VARCHAR(40) NOT NULL,
    institution VARCHAR(120) NOT NULL,
    status VARCHAR(30) NOT NULL CHECK (status IN ('NAO_CONECTADO','AGUARDANDO_CONSENTIMENTO','CONECTADO','ATUALIZANDO','DESATUALIZADO','ERRO','EXPIRADO','REVOGADO')),
    external_ref VARCHAR(200),
    consent_expires_at TIMESTAMPTZ,
    last_sync_at TIMESTAMPTZ,
    last_error VARCHAR(200),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX connection_owner_idx ON connection(owner_id, created_at DESC);
CREATE UNIQUE INDEX connection_provider_ref_idx ON connection(provider, external_ref) WHERE external_ref IS NOT NULL;

-- Eventos de webhook já processados: idempotência e proteção contra repetição.
CREATE TABLE webhook_event (
    provider VARCHAR(40) NOT NULL,
    event_id VARCHAR(200) NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    correlation_id VARCHAR(100),
    PRIMARY KEY (provider, event_id)
);
