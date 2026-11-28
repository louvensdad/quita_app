-- Desfazer um ajuste de saldo: a reversão é um segundo ajuste (de volta ao saldo anterior) ligado ao original,
-- como em payment. previous_confirmed_at guarda a confirmação que existia antes, para a reversão restaurá-la.
-- Ajustes gravados antes desta migração ficam com previous_confirmed_known = false: ao desfazer, a confirmação de hoje é mantida.
ALTER TABLE balance_adjustment
    ADD COLUMN status VARCHAR(20) NOT NULL DEFAULT 'RECORDED' CHECK (status IN ('RECORDED', 'REVERSED')),
    ADD COLUMN source VARCHAR(20) NOT NULL DEFAULT 'MANUAL' CHECK (source IN ('MANUAL', 'REVERSAL')),
    ADD COLUMN reverses_id UUID REFERENCES balance_adjustment(id),
    ADD COLUMN reversed_by_id UUID REFERENCES balance_adjustment(id),
    ADD COLUMN previous_confirmed_at DATE,
    ADD COLUMN previous_confirmed_known BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE balance_adjustment ALTER COLUMN previous_confirmed_known SET DEFAULT true;
CREATE UNIQUE INDEX balance_adjustment_one_reversal_idx ON balance_adjustment(reverses_id) WHERE reverses_id IS NOT NULL;
CREATE INDEX balance_adjustment_debt_idx ON balance_adjustment(debt_id, created_at DESC);
