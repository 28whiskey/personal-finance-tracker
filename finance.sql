-- ============================================================
--  Personal Finance Tracker — schema (improved rewrite)
--  Database: finance
--
--  Fixes vs. the original file:
--   [SQL-1] "DEFAULR" typo  ->  DEFAULT      (original never created the table!)
--   [SQL-2] missing comma in accounts          (original never created the table!)
--   [SQL-3] create accounts BEFORE transactions (the FK needs it to exist)
--   [SQL-4] CHECK constraints on type and amount
--   [SQL-5] account_id is NOT NULL (a transaction must belong to an account)
--   [SQL-6] unique account names, 3-letter currency codes
--   [SQL-7] indexes on the foreign key and the date
--   [SQL-8] the whole script runs in ONE transaction (no half-built schema)
-- ============================================================

BEGIN;

-- Drop the child table first: it is the one that references the other.
DROP TABLE IF EXISTS transactions;

DROP TABLE IF EXISTS accounts;

-- ---------------------------- accounts ----------------------------
CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE, -- [SQL-6]
    balance DECIMAL(12, 2) NOT NULL DEFAULT 0,
    account_type VARCHAR(30) NOT NULL DEFAULT 'Cash',
    currency VARCHAR(3) NOT NULL DEFAULT 'NGN', -- [SQL-6] e.g. NGN, USD
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -------------------------- transactions -------------------------
CREATE TABLE transactions (
    transaction_id SERIAL PRIMARY KEY,
    transaction_type VARCHAR(20) NOT NULL CHECK (
        transaction_type IN ('income', 'expense')
    ), -- [SQL-4]
    transaction_date DATE NOT NULL DEFAULT CURRENT_DATE, -- [SQL-1] was DEFAULR
    transaction_amount DECIMAL(12, 2) NOT NULL CHECK (transaction_amount >= 0), -- [SQL-4]
    category VARCHAR(60),
    description TEXT,
    payment_method VARCHAR(30) NOT NULL DEFAULT 'Cash',
    account_id INTEGER NOT NULL -- [SQL-5]
    REFERENCES accounts (id)
    -- no ON DELETE: by default an account that still has
    -- transactions CANNOT be deleted. Safe for money data.
);
-- created_at is handy for auditing; it does not replace transaction_date,
-- which is the date the user says the money moved.

-- Postgres does NOT index foreign keys automatically — do it by hand.  [SQL-7]
CREATE INDEX idx_transactions_account ON transactions (account_id);

CREATE INDEX idx_transactions_date ON transactions (transaction_date);

COMMIT;

-- ⚠️  This script DROPS all data every time it runs. That is fine for a
--     first project, but for real use:
--       * back up first:      pg_dump finance > backup.sql
--       * prefer migrations:  ALTER TABLE ... instead of DROP/CREATE
--       * never run it on a database with data you care about.