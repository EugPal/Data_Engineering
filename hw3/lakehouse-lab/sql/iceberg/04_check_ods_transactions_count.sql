-- HW3 check #1
-- Save result to a local file (Spark SQL)
-- Output: /tmp/check_ods_transactions_count

SELECT count(*) AS ods_transactions_cnt
FROM lake.ods.transactions;

