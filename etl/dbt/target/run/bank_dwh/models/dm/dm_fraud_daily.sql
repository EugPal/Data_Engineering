
  
    
    
    
        
         


        insert into `bank_dwh`.`dm_fraud_daily__dbt_backup`
        ("event_date", "fraud_type", "cases_count")

SELECT
    event_date,
    fraud_type,
    count(*) AS cases_count
FROM `bank_dwh`.`cdm_fraud_cases`
GROUP BY event_date, fraud_type
  