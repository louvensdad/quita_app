CREATE TABLE app_user (
    id UUID PRIMARY KEY,
    oidc_subject VARCHAR(255) NOT NULL UNIQUE,
    display_name VARCHAR(120),
    locale VARCHAR(10) NOT NULL DEFAULT 'pt-BR',
    timezone VARCHAR(64) NOT NULL DEFAULT 'America/Sao_Paulo',
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE budget (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    income_cents BIGINT NOT NULL CHECK (income_cents >= 0),
    essentials_cents BIGINT NOT NULL CHECK (essentials_cents >= 0),
    reserve_cents BIGINT NOT NULL CHECK (reserve_cents >= 0),
    pay_day SMALLINT CHECK (pay_day BETWEEN 1 AND 31),
    version BIGINT NOT NULL DEFAULT 1,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(owner_id)
);

CREATE TABLE debt (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    creditor VARCHAR(120) NOT NULL,
    name VARCHAR(120) NOT NULL,
    balance_cents BIGINT NOT NULL CHECK (balance_cents >= 0),
    monthly_rate NUMERIC(9,4),
    minimum_cents BIGINT NOT NULL CHECK (minimum_cents >= 0),
    due_day SMALLINT CHECK (due_day BETWEEN 1 AND 31),
    essential_risk BOOLEAN NOT NULL DEFAULT false,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    source VARCHAR(24) NOT NULL DEFAULT 'MANUAL',
    version BIGINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (monthly_rate IS NULL OR monthly_rate >= 0)
);
CREATE INDEX debt_owner_status_idx ON debt(owner_id, status);

CREATE TABLE payment (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    debt_id UUID NOT NULL REFERENCES debt(id),
    amount_cents BIGINT NOT NULL CHECK (amount_cents > 0),
    paid_on DATE NOT NULL,
    source VARCHAR(24) NOT NULL DEFAULT 'MANUAL',
    idempotency_key VARCHAR(128) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'RECORDED',
    reversed_payment_id UUID REFERENCES payment(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(owner_id, idempotency_key)
);
CREATE INDEX payment_owner_date_idx ON payment(owner_id, paid_on DESC);

CREATE TABLE plan_version (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES app_user(id),
    version BIGINT NOT NULL,
    strategy VARCHAR(20) NOT NULL,
    budget_cents BIGINT NOT NULL CHECK (budget_cents >= 0),
    assumptions JSONB NOT NULL DEFAULT '{}'::jsonb,
    input_snapshot JSONB NOT NULL,
    result JSONB NOT NULL,
    engine_version VARCHAR(24) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(owner_id, version)
);

CREATE TABLE audit_event (
    id UUID PRIMARY KEY,
    actor_id UUID NOT NULL REFERENCES app_user(id),
    action VARCHAR(80) NOT NULL,
    resource_type VARCHAR(40) NOT NULL,
    resource_id UUID,
    correlation_id VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
