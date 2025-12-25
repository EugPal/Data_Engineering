# HW 3: Lakehouse

В рамках задания был выбран трек **Paimon + Flink**.  


1. Окружение

- Docker + Docker Compose
- Apache Flink 1.20.3
- Apache Paimon 1.2.0
- MinIO (S3-compatible storage)


2. Запуск окружения:

docker compose -f docker/compose-paimon.yml up -d --build

Контейнеры Flink, MinIO и вспомогательные сервисы успешно запущены.

Проверка наличия Paimon:

docker compose -f docker/compose-paimon.yml exec flink-jobmanager \
  bash -lc 'ls -lah /opt/flink/lib | grep -i paimon'


3. Создание таблиц и загрузка данных

Последовательно выполнены SQL-скрипты:

./sql/paimon/01_tables.sql   -- создание ODS и DM таблиц
./sql/paimon/02_ingest.sql   -- ingest данных из S3 (MinIO) в ODS
./sql/paimon/03_dm.sql       -- расчёт витрины

Проверка данных через Flink SQL Client:

docker exec -it <flink-jobmanager-container> ./bin/sql-client.sh


4. Выполнены проверки:

CREATE CATALOG IF NOT EXISTS paimon WITH (
  'type' = 'paimon',
  'warehouse' = 's3a://lake/paimon'
);
USE CATALOG paimon;

SELECT count(*) FROM ods_transactions;
SELECT * FROM dm_daily_revenue_by_merchant ORDER BY dt DESC, merchant_id LIMIT 20;

Данные присутствуют.


5. Результаты

Созданы два SQL-файла по аналогии с 04_flush.sql:

sql/paimon/05_check_ods_transactions_count.sql

sql/paimon/06_check_dm_daily_revenue_preview.sql

Оба файла:

- создают каталог paimon

- используют TABLEAU режим

- выполняют check-запросы


Результаты сохранены в файлы:

check_ods_transactions_count.txt:	результат SELECT count(*) FROM ods_transactions
check_dm_daily_revenue_preview.txt:	preview витрины dm_daily_revenue_by_merchant
dm_preview.txt:                    	preview витрины из 04_flush.sql

