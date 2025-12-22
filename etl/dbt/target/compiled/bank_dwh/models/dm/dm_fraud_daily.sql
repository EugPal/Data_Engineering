

SELECT
    event_date,
    fraud_type,
    count(*) AS cases_count
FROM `bank_dwh`.`cdm_fraud_cases`
GROUP BY event_date, fraud_type