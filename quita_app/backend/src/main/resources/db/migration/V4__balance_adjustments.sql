-- Ajuste de saldo: o credor informou um saldo diferente do cadastrado (juros, correção, erro de cadastro).
-- Não é pagamento: fica separado de payment, que exige valor positivo e nunca altera saldo.
CREATE TABLE balance_adjustment (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    debt_id UUID NOT NULL REFERENCES debt(id),
    previous_cents BIGINT NOT NULL CHECK (previous_cents >= 0),
    new_cents BIGINT NOT NULL CHECK (new_cents >= 0),
    adjusted_on DATE NOT NULL,
    idempotency_key VARCHAR(128) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (new_cents <> previous_cents),
    UNIQUE (owner_id, idempotency_key)
);
CREATE INDEX balance_adjustment_owner_idx ON balance_adjustment(owner_id, created_at DESC);
