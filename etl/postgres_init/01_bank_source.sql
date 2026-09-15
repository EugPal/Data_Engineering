-- =====================================================================
-- Local development source database (OLTP) for the ETL / CDC pipeline.
--
-- The original project pointed at an external managed PostgreSQL that is
-- no longer reachable. This script seeds a self-contained local source so
-- the Airflow DAGs and dbt models can be exercised end-to-end.
--
-- Schema/columns mirror what the DAGs SELECT from `bank.*`.
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS bank;

-- ---------------------------------------------------------------------
-- customer
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bank.customer (
    customer_id   INT PRIMARY KEY,
    customer_uuid UUID        NOT NULL DEFAULT gen_random_uuid(),
    full_name     TEXT        NOT NULL,
    birth_date    DATE        NOT NULL,
    email         TEXT        NOT NULL,
    phone         TEXT        NOT NULL,
    city          TEXT        NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_deleted    BOOLEAN     NOT NULL DEFAULT false
);

-- ---------------------------------------------------------------------
-- account
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bank.account (
    account_id           INT PRIMARY KEY,
    account_number       TEXT        NOT NULL,
    customer_id          INT         NOT NULL REFERENCES bank.customer(customer_id),
    currency_code        CHAR(3)     NOT NULL,
    opened_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    closed_at            TIMESTAMPTZ,
    status               TEXT        NOT NULL,
    daily_transfer_limit NUMERIC(18,2) NOT NULL DEFAULT 0,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_deleted           BOOLEAN     NOT NULL DEFAULT false
);

-- ---------------------------------------------------------------------
-- card
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bank.card (
    card_id     INT PRIMARY KEY,
    card_number TEXT        NOT NULL,
    account_id  INT         NOT NULL REFERENCES bank.account(account_id),
    status      TEXT        NOT NULL,
    opened_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    closed_at   TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_deleted  BOOLEAN     NOT NULL DEFAULT false
);

-- ---------------------------------------------------------------------
-- terminal
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bank.terminal (
    terminal_id   INT PRIMARY KEY,
    terminal_code TEXT        NOT NULL,
    city          TEXT        NOT NULL,
    country       TEXT        NOT NULL,
    latitude      DOUBLE PRECISION NOT NULL,
    longitude     DOUBLE PRECISION NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_working    BOOLEAN     NOT NULL DEFAULT true,
    is_deleted    BOOLEAN     NOT NULL DEFAULT false
);

-- ---------------------------------------------------------------------
-- transaction
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bank.transaction (
    txn_id        BIGINT PRIMARY KEY,
    card_id       INT         NOT NULL REFERENCES bank.card(card_id),
    terminal_id   INT         NOT NULL REFERENCES bank.terminal(terminal_id),
    txn_ts        TIMESTAMPTZ NOT NULL DEFAULT now(),
    amount        NUMERIC(18,2) NOT NULL,
    currency_code CHAR(3)     NOT NULL,
    txn_type      TEXT        NOT NULL,
    status        TEXT        NOT NULL
);

-- =====================================================================
-- Seed data
-- =====================================================================
INSERT INTO bank.customer (customer_id, full_name, birth_date, email, phone, city) VALUES
    (1, 'Ivan Petrov',    '1988-03-12', 'ivan.petrov@example.com',    '+7-900-100-0001', 'Moscow'),
    (2, 'Anna Sidorova',  '1992-07-25', 'anna.sidorova@example.com',  '+7-900-100-0002', 'Saint Petersburg'),
    (3, 'Sergey Ivanov',  '1979-11-03', 'sergey.ivanov@example.com',  '+7-900-100-0003', 'Kazan'),
    (4, 'Maria Kuznetsova','1995-01-18','maria.kuz@example.com',       '+7-900-100-0004', 'Novosibirsk'),
    (5, 'Dmitry Volkov',  '1985-06-30', 'dmitry.volkov@example.com',  '+7-900-100-0005', 'Moscow')
ON CONFLICT (customer_id) DO NOTHING;

INSERT INTO bank.account (account_id, account_number, customer_id, currency_code, status, daily_transfer_limit) VALUES
    (101, '40817810000000000101', 1, 'RUB', 'ACTIVE', 500000.00),
    (102, '40817810000000000102', 2, 'RUB', 'ACTIVE', 300000.00),
    (103, '40817840000000000103', 3, 'USD', 'ACTIVE', 10000.00),
    (104, '40817810000000000104', 4, 'RUB', 'BLOCKED', 100000.00),
    (105, '40817978000000000105', 5, 'EUR', 'ACTIVE', 20000.00)
ON CONFLICT (account_id) DO NOTHING;

INSERT INTO bank.card (card_id, card_number, account_id, status) VALUES
    (1001, '4276000000001001', 101, 'ACTIVE'),
    (1002, '4276000000001002', 102, 'ACTIVE'),
    (1003, '5536000000001003', 103, 'ACTIVE'),
    (1004, '4276000000001004', 104, 'BLOCKED'),
    (1005, '5536000000001005', 105, 'ACTIVE')
ON CONFLICT (card_id) DO NOTHING;

INSERT INTO bank.terminal (terminal_id, terminal_code, city, country, latitude, longitude, is_working) VALUES
    (11, 'ATM-MSK-001', 'Moscow',           'RU', 55.7558, 37.6173, true),
    (12, 'ATM-SPB-001', 'Saint Petersburg', 'RU', 59.9311, 30.3609, true),
    (13, 'ATM-KZN-001', 'Kazan',            'RU', 55.8304, 49.0661, true),
    (14, 'ATM-NSK-001', 'Novosibirsk',      'RU', 55.0084, 82.9357, false)
ON CONFLICT (terminal_id) DO NOTHING;

INSERT INTO bank.transaction (txn_id, card_id, terminal_id, txn_ts, amount, currency_code, txn_type, status) VALUES
    (500001, 1001, 11, now() - interval '5 days',  1500.00, 'RUB', 'WITHDRAWAL', 'SUCCESS'),
    (500002, 1002, 12, now() - interval '4 days',  3200.50, 'RUB', 'WITHDRAWAL', 'SUCCESS'),
    (500003, 1003, 13, now() - interval '3 days',   150.00, 'USD', 'WITHDRAWAL', 'SUCCESS'),
    (500004, 1001, 11, now() - interval '2 days',   500.00, 'RUB', 'DEPOSIT',    'SUCCESS'),
    (500005, 1005, 12, now() - interval '1 days',   980.00, 'EUR', 'WITHDRAWAL', 'DECLINED'),
    (500006, 1002, 13, now() - interval '12 hours', 7500.00,'RUB', 'WITHDRAWAL', 'SUCCESS'),
    (500007, 1003, 11, now() - interval '2 hours',   60.00, 'USD', 'BALANCE',    'SUCCESS')
ON CONFLICT (txn_id) DO NOTHING;

-- =====================================================================
-- Logical replication objects for Debezium CDC
-- (publication.autocreate.mode is disabled in the connector configs)
-- =====================================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'bankcdc_pub') THEN
        CREATE PUBLICATION bankcdc_pub FOR TABLE bank.card, bank.transaction;
    END IF;
END
$$;
