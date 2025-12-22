
  
    
    
    
        
         


        insert into `bank_dwh`.`cdm_fraud_cases__dbt_backup`
        ("fraud_case_id", "event_ts", "event_date", "customer_id", "card_id", "account_id", "terminal_id", "tx_count", "total_amount", "fraud_type")

-- CDM: fraud cases
-- 3 сценария из new_events.py:
-- 1) rapid_withdrawals_diff_terminals
-- 2) fraud_after_card_closed
-- 3) fraud_amount_probe (amount probing)

WITH tx AS (
    SELECT
        txn_id,
        txn_ts,
        toDate(txn_ts) AS event_date,

        customer_id,
        card_id,
        account_id,
        terminal_id,
        terminal_city,

        amount,
        currency_code,
        txn_type,
        status
    FROM `bank_dwh`.`ods_fact_atm_transaction`
    WHERE txn_type = 'atm_withdrawal'
),

/* ---------------------------
   1) Rapid withdrawals in different terminals
   генерируется: 3..6 операций в течение ~1..3 минут между ними, терминалы разные,
   статусы: почти все approved, последняя может быть declined/reversed
--------------------------- */
rapid_base AS (
    SELECT
        *,
        -- разрыв сессии, если пауза больше 5 минут
        if(
            txn_ts - lagInFrame(txn_ts) OVER (PARTITION BY card_id ORDER BY txn_ts)
              > toIntervalMinute(5),
            1, 0
        ) AS is_new_session
    FROM tx
),
rapid_sess AS (
    SELECT
        *,
        sum(is_new_session) OVER (PARTITION BY card_id ORDER BY txn_ts) AS sess_id
    FROM rapid_base
),
rapid_cases AS (
    SELECT
        -- кейс = первая транзакция сессии
        min(txn_id) AS fraud_case_id,
        min(txn_ts) AS event_ts,
        toDate(min(txn_ts)) AS event_date,

        any(customer_id) AS customer_id,
        card_id,
        any(account_id) AS account_id,

        -- характеристики серии
        count(*) AS tx_count,
        uniqExact(terminal_id) AS terminals_cnt,
        groupUniqArray(terminal_city) AS terminal_cities,
        sum(amount) AS total_amount,

        'rapid_withdrawals' AS fraud_type
    FROM rapid_sess
    GROUP BY card_id, sess_id
    HAVING
        tx_count >= 3
        AND terminals_cnt >= 2
        AND (max(txn_ts) - min(txn_ts)) <= toIntervalMinute(20)
),

/* ---------------------------
   2) After card blocked: declined withdrawals shortly after
   В new_events.py: карту переводят в status='blocked',
   потом 1..3 txn со status='declined', atm_withdrawal, через +1,+2,+3 минуты
   В ODS-факте нет статуса карты, только статус транзакции.
   Поэтому детектируем паттерн:
     для одной карты есть серия declined снятий в течение <=10 минут.
--------------------------- */
closed_base AS (
    SELECT
        *,
        if(
            txn_ts - lagInFrame(txn_ts) OVER (PARTITION BY card_id ORDER BY txn_ts)
              > toIntervalMinute(10),
            1, 0
        ) AS is_new_session
    FROM tx
    WHERE status = 'declined'
),
closed_sess AS (
    SELECT
        *,
        sum(is_new_session) OVER (PARTITION BY card_id ORDER BY txn_ts) AS sess_id
    FROM closed_base
),
closed_cases AS (
    SELECT
        min(txn_id) AS fraud_case_id,
        min(txn_ts) AS event_ts,
        toDate(min(txn_ts)) AS event_date,

        any(customer_id) AS customer_id,
        card_id,
        any(account_id) AS account_id,

        count(*) AS tx_count,
        uniqExact(terminal_id) AS terminals_cnt,
        sum(amount) AS total_amount,

        'card_closed_then_used' AS fraud_type
    FROM closed_sess
    GROUP BY card_id, sess_id
    HAVING
        tx_count >= 1
        AND tx_count <= 4
        AND (max(txn_ts) - min(txn_ts)) <= toIntervalMinute(15)
),

/* ---------------------------
   3) Amount probe: decreasing amounts, short gaps, same card+terminal
   В new_events.py:
     attempts 3..5
     gap 20..120 sec
     amount decreases each attempt (starting from high)
     statuses: declined...declined...(approved|declined)
--------------------------- */
probe_base AS (
    SELECT
        *,
        lagInFrame(txn_ts) OVER (PARTITION BY card_id, terminal_id ORDER BY txn_ts) AS prev_ts,
        lagInFrame(amount) OVER (PARTITION BY card_id, terminal_id ORDER BY txn_ts) AS prev_amount,
        if(
            txn_ts - lagInFrame(txn_ts) OVER (PARTITION BY card_id, terminal_id ORDER BY txn_ts)
              > toIntervalSecond(180),
            1, 0
        ) AS is_new_session,
        if(amount < lagInFrame(amount) OVER (PARTITION BY card_id, terminal_id ORDER BY txn_ts), 1, 0) AS is_decrease
    FROM tx
    WHERE currency_code = 'RUB'
),
probe_sess AS (
    SELECT
        *,
        sum(is_new_session) OVER (PARTITION BY card_id, terminal_id ORDER BY txn_ts) AS sess_id
    FROM probe_base
),
probe_cases AS (
    SELECT
        min(txn_id) AS fraud_case_id,
        min(txn_ts) AS event_ts,
        toDate(min(txn_ts)) AS event_date,

        any(customer_id) AS customer_id,
        card_id,
        any(account_id) AS account_id,
        terminal_id,

        count(*) AS tx_count,
        sum(amount) AS total_amount,
        sum(is_decrease) AS decreases_cnt,
        max(amount) AS max_amount,
        min(amount) AS min_amount,

        'amount_probe' AS fraud_type
    FROM probe_sess
    GROUP BY card_id, terminal_id, sess_id
    HAVING
        tx_count >= 3
        AND (max(txn_ts) - min(txn_ts)) <= toIntervalMinute(15)
        AND (max_amount - min_amount) >= 500
        AND decreases_cnt >= (tx_count - 2)  -- почти все шаги убывающие
)

SELECT
    fraud_case_id,
    event_ts,
    event_date,
    customer_id,
    card_id,
    account_id,
    cast(NULL as Nullable(Int32)) AS terminal_id,
    tx_count,
    total_amount,
    fraud_type
FROM rapid_cases

UNION ALL

SELECT
    fraud_case_id,
    event_ts,
    event_date,
    customer_id,
    card_id,
    account_id,
    cast(NULL as Nullable(Int32)) AS terminal_id,
    tx_count,
    total_amount,
    fraud_type
FROM closed_cases

UNION ALL

SELECT
    fraud_case_id,
    event_ts,
    event_date,
    customer_id,
    card_id,
    account_id,
    terminal_id,
    tx_count,
    total_amount,
    fraud_type
FROM probe_cases
  