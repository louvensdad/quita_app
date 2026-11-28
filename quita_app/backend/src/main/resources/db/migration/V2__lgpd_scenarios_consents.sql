-- Confirmação de saldo pelo usuário e chave de importação (evita duplicar dívidas importadas).
ALTER TABLE debt ADD COLUMN confirmed_at DATE;
ALTER TABLE debt ADD COLUMN import_key VARCHAR(80);
CREATE UNIQUE INDEX debt_owner_import_key_idx ON debt(owner_id, import_key) WHERE import_key IS NOT NULL;

-- Cenários salvos: parâmetros e resumo do resultado calculado pelo servidor.
CREATE TABLE scenario (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    name VARCHAR(60) NOT NULL,
    parameters JSONB NOT NULL,
    result JSONB NOT NULL,
    engine_version VARCHAR(24) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX scenario_owner_idx ON scenario(owner_id, created_at DESC);

-- Consentimentos (LGPD): finalidade, versão do termo, concessão e revogação.
CREATE TABLE consent (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    purpose VARCHAR(40) NOT NULL,
    terms_version VARCHAR(20) NOT NULL,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at TIMESTAMPTZ
);
CREATE UNIQUE INDEX consent_active_idx ON consent(owner_id, purpose) WHERE revoked_at IS NULL;

-- A auditoria guarda só o identificador pseudônimo do ator e precisa sobreviver à exclusão da conta.
ALTER TABLE audit_event DROP CONSTRAINT audit_event_actor_id_fkey;
CREATE INDEX audit_event_actor_idx ON audit_event(actor_id, created_at DESC);
