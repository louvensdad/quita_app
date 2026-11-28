-- Guardar e investir: caixinhas com meta, movimentos manuais (guardar > 0, retirar < 0) e o plano de aporte.
-- Nada aqui movimenta dinheiro: são registros feitos pela pessoa.
CREATE TABLE savings_goal (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    name VARCHAR(60) NOT NULL,
    kind VARCHAR(20) NOT NULL CHECK (kind IN ('reserva', 'objetivo', 'investimento')),
    target_cents BIGINT NOT NULL CHECK (target_cents >= 0),
    import_key VARCHAR(80),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX savings_goal_owner_idx ON savings_goal(owner_id, created_at);
CREATE UNIQUE INDEX savings_goal_owner_import_key_idx ON savings_goal(owner_id, import_key) WHERE import_key IS NOT NULL;

CREATE TABLE savings_move (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    goal_id UUID NOT NULL REFERENCES savings_goal(id) ON DELETE CASCADE,
    amount_cents BIGINT NOT NULL CHECK (amount_cents <> 0),
    moved_on DATE NOT NULL,
    idempotency_key VARCHAR(128) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (owner_id, idempotency_key)
);
CREATE INDEX savings_move_goal_idx ON savings_move(goal_id);
CREATE INDEX savings_move_owner_idx ON savings_move(owner_id, moved_on DESC, created_at DESC);

CREATE TABLE savings_plan (
    owner_id UUID PRIMARY KEY REFERENCES app_user(id),
    monthly_cents BIGINT NOT NULL CHECK (monthly_cents >= 0),
    monthly_rate NUMERIC(7, 4) NOT NULL CHECK (monthly_rate >= 0 AND monthly_rate <= 20),
    months INTEGER NOT NULL CHECK (months BETWEEN 1 AND 600),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
