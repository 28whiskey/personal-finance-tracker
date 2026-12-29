-- ============================================================
--  Personal Finance Tracker — safe schema setup / migration
--  Database: finance
--
--  This file is safe to run on a new database and on an older
--  finance tracker database. It does NOT drop existing data.
--
--  It ensures that:
--   * holders(holder_id, name) exists;
--   * accounts has holder_id and bank_name;
--   * old accounts.name values are copied to bank_name;
--   * old accounts.holder_name values are copied to holders;
--   * accounts without a holder name are assigned to "Self";
--   * transactions and the required indexes exist.
-- ============================================================

BEGIN;

-- ---------------------------- holders -----------------------------
CREATE TABLE IF NOT EXISTS holders (
    holder_id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL CHECK (length(name) > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_holders_name_unique ON holders (LOWER(name));

-- ---------------------------- accounts ----------------------------
-- IF NOT EXISTS leaves an existing table untouched; the ALTER statements
-- below add any missing columns without removing existing rows.
CREATE TABLE IF NOT EXISTS accounts (
    id SERIAL PRIMARY KEY,
    holder_id INTEGER,
    bank_name VARCHAR(50),
    balance DECIMAL(14, 2) NOT NULL DEFAULT 0,
    account_type VARCHAR(30) NOT NULL DEFAULT 'Cash',
    currency VARCHAR(3) NOT NULL DEFAULT 'NGN',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE accounts ADD COLUMN IF NOT EXISTS holder_id INTEGER;

ALTER TABLE accounts ADD COLUMN IF NOT EXISTS bank_name VARCHAR(50);

ALTER TABLE accounts
ADD COLUMN IF NOT EXISTS balance DECIMAL(14, 2) NOT NULL DEFAULT 0;

ALTER TABLE accounts
ADD COLUMN IF NOT EXISTS account_type VARCHAR(30) NOT NULL DEFAULT 'Cash';

ALTER TABLE accounts
ADD COLUMN IF NOT EXISTS currency VARCHAR(3) NOT NULL DEFAULT 'NGN';

ALTER TABLE accounts
ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();

-- Copy the old account name (name) into bank_name. to_jsonb() lets this
-- statement work whether or not the old name column still exists.
UPDATE accounts
SET
    bank_name = COALESCE(
        NULLIF(bank_name, ''),
        NULLIF(
            (
                to_jsonb (accounts) ->> 'name'
            ),
            ''
        ),
        'Unnamed'
    );

-- Copy old holder names into holders. Only accounts without holder_id need
-- migration, so running this file again does not create extra holders.
INSERT INTO
    holders (name)
SELECT DISTINCT
    COALESCE(
        NULLIF(
            (
                to_jsonb (a) ->> 'holder_name'
            ),
            ''
        ),
        'Self'
    )
FROM accounts a
WHERE
    a.holder_id IS NULL ON CONFLICT DO NOTHING;

-- Link each migrated account to its holder.
UPDATE accounts a
SET
    holder_id = h.holder_id
FROM holders h
WHERE
    a.holder_id IS NULL
    AND lower(h.name) = lower(
        COALESCE(
            NULLIF(
                (
                    to_jsonb (a) ->> 'holder_name'
                ),
                ''
            ),
            'Self'
        )
    );

-- Accounts from the original schema had no holder name: assign them to Self.
INSERT INTO
    holders (name)
SELECT 'Self'
WHERE
    EXISTS (
        SELECT 1
        FROM accounts
        WHERE
            holder_id IS NULL
    ) ON CONFLICT DO NOTHING;

UPDATE accounts a
SET
    holder_id = (
        SELECT h.holder_id
        FROM holders h
        WHERE
            lower(h.name) = lower('Self')
    )
WHERE
    a.holder_id IS NULL;

-- The old columns are no longer needed after their values were copied.
ALTER TABLE accounts DROP COLUMN IF EXISTS holder_name;

ALTER TABLE accounts DROP COLUMN IF EXISTS name;

ALTER TABLE accounts ALTER COLUMN holder_id SET NOT NULL;

ALTER TABLE accounts ALTER COLUMN bank_name SET NOT NULL;

-- Add the holder foreign key once. The named check makes this safe to rerun.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conrelid = 'accounts'::regclass
          AND conname = 'accounts_holder_id_fkey'
    ) THEN
        ALTER TABLE accounts
            ADD CONSTRAINT accounts_holder_id_fkey
            FOREIGN KEY (holder_id) REFERENCES holders (holder_id)
            ON DELETE RESTRICT;
    END IF;
END
$$;

-- Older databases may already contain duplicate account names. Create a
-- unique index only when the data permits it; otherwise keep a normal index
-- so the migration itself does not fail.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM accounts
        GROUP BY holder_id, bank_name
        HAVING count(*) > 1
    ) THEN
        CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_holder_bank
            ON accounts (holder_id, bank_name);
    ELSE
        CREATE INDEX IF NOT EXISTS idx_accounts_holder_bank
            ON accounts (holder_id, bank_name);
        RAISE NOTICE 'Duplicate bank names found; kept a non-unique index.';
    END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_accounts_holder_id ON accounts (holder_id);

-- -------------------------- transactions -------------------------
CREATE TABLE IF NOT EXISTS transactions (
    transaction_id SERIAL PRIMARY KEY,
    transaction_type VARCHAR(20) NOT NULL CHECK (
        transaction_type IN ('income', 'expense')
    ),
    transaction_date DATE NOT NULL DEFAULT CURRENT_DATE,
    transaction_amount DECIMAL(14, 2) NOT NULL CHECK (transaction_amount > 0),
    category VARCHAR(60),
    description TEXT,
    payment_method VARCHAR(30) NOT NULL DEFAULT 'Cash',
    account_id INTEGER NOT NULL REFERENCES accounts (id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS idx_transactions_account ON transactions (account_id);

CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions (transaction_date);

COMMIT;

-- Existing account balances are left unchanged. If an old database already
-- contains transactions, review its opening balances before adding any new
-- opening-balance transactions; do not count an old balance twice.