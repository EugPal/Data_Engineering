-- Check #1: ODS row count
CREATE CATALOG IF NOT EXISTS paimon WITH (
  'type' = 'paimon',
  'warehouse' = 's3a://lake/paimon'
);
USE CATALOG paimon;
SET 'table.dml-sync' = 'true';
SET 'execution.runtime-mode' = 'BATCH';
SET sql-client.execution.result-mode=TABLEAU;

SELECT count(*) FROM ods_transactions;
