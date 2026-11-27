-- Personal Finance Tracker
-- Database: finance
DROP TABLE IF EXISTS transactions;

DROP TABLE IF EXISTS accounts;

-- Track transactions
CREATE TABLE transactions (
    transaction_id SERIAL PRIMARY KEY,
    transaction_type VARCHAR(20) NOT NULL,
    transaction_date DATE NOT NULL DEFAULR CURRENT_DATE,
    transaction_amount DECIMAL(10, 2) NOT NULL,
    category VARCHAR(60),
    description TEXT,
    payment_method VARCHAR(30) DEFAULT 'Cash',
    account_id INTEGER REFERENCES accounts (id)
);

-- Track accounts
CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    balance DECIMAL(10, 2) NOT NULL DEFAULT 0 account_type VARCHAR(30) DEFAULT 'Cash',
    currency VARCHAR(10) DEFAULT 'NGN'
);