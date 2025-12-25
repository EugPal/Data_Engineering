-- HW3 check #2
-- Save result to a local file (Spark SQL)
-- Output: /tmp/check_dm_daily_revenue_preview

SELECT *
FROM lake.dm.daily_revenue_by_merchant
ORDER BY dt DESC, merchant_id
LIMIT 200;

