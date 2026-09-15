# Data Engineering Pipeline — ETL + CDC (Airflow + dbt + ClickHouse + Debezium)

1. Описание
   
Учебный проект реализует полноценный data engineering-конвейер:

- загрузка данных из внешнего PostgreSQL-источника
- оркестрация в Apache Airflow
- трансформации с использованием dbt
- хранение в ClickHouse
- последовательные слои данных **STG → RAW → ODS**
- поддержка трёх режимов загрузки: **Snapshot, Incremental и CDC**
- историзация измерений по **SCD2**
- построение витрин (dim/fact)

2. Состав стека

| Компонент             | Назначение                               |
| --------------------- | ---------------------------------------- |
| PostgreSQL (в облаке) | Источник данных                          |
| Airflow               | Оркестрация ETL и CDC DAG'ов             |
| dbt                   | Трансформации данных (raw → ods → marts) |
| ClickHouse            | Хранилище DWH                            |
| Kafka                 | Шина событий для CDC                     |
| Debezium              | CDC с PostgreSQL                         |
| cdc-consumer          | Пишет события из Kafka в ClickHouse      |
| Docker Compose        | Локальный запуск всех сервисов           |


3. Запуск

Локальный запуск полностью самодостаточный: вместо недоступного внешнего
PostgreSQL поднимается локальный источник `postgres-src`, засеянный тестовыми
данными (`etl/postgres_init/`) с включённой логической репликацией для CDC.

    cd etl
    cp .env.example .env          # значения по умолчанию указывают на postgres-src
    docker compose up -d

После запуска доступны сервисы:

- Airflow: http://localhost:8080 (admin / admin)
- ClickHouse HTTP: http://localhost:8123 (airflow / airflow)
- Kafka: localhost:9092
- Debezium REST: http://localhost:8083
- Metabase: http://localhost:3000
- Источник PostgreSQL: localhost:5432 (bank / bank, БД bank_src)

Примечание для Cloud Agent: установка Docker, настройка storage-драйвера
(fuse-overlayfs), сетевые правки моста и подъём стека автоматизированы в
`.cursor/install.sh` и `.cursor/start.sh` (см. `.cursor/environment.json`).


4. Airflow DAGs

- Первичная загрузка данных (Snapshot)

    DAG: dbt_incremental_dag

    Что делает:

    - прогоняет dbt-модели
    - загружает STG → RAW → ODS
    - формирует таблицы dim и fact
    Результат: ClickHouse получает первый слой данных.

- Мониторинг CDC

    DAG: cdc_monitoring

    - проверяет статус Debezium коннекторов
    - гарантирует, что CDC поток активен


- Поступление CDC-событий

DAG: cdc_to_dwh

- читает таблицы stg_cdc_*
- обновляет raw层
- поддерживает SCD2
- обновляет fact таблицы


5. DBT-модели

Слои

- stg — сырые выгрузки из источника (snapshot)
- raw — приведение типов, первичные ключи, инкременты
- ods — очищенные бизнес-объекты
- marts — dim и fact

Поддерживаемые функции:

| Функция     | Реализована |
| ----------- | ----------- |
| Snapshot    | ✔           |
| Incremental | ✔           |
| CDC         | ✔           |
| stg → raw   | ✔           |
| raw → ods   | ✔           |
| dbt         | ✔           |
| dim / fact  | ✔           |
| SCD2        | ✔           |


6. ClickHouse модели

Примеры таблиц:

Детали:
- stg_customer, raw_customer, ods_dim_customer
- stg_transaction, raw_transaction, ods_fact_atm_transaction

CDC:
- stg_cdc_card
- stg_cdc_transaction

SCD2:
- ods_dim_card_scd2
- 

7. CDC (Debezium + Kafka)

Подняты 2 коннектора:

- bank-card-cdc
- bank-transaction-cdc

curl http://localhost:8083/connectors
curl http://localhost:8083/connectors/bank-card-cdc/status

Проект основан на шаблоне:
https://github.com/Sindbag/de-hw-dwh-boilerplate
