from datetime import datetime

from airflow import DAG
from airflow.operators.bash import BashOperator


DBT_PROJECT_DIR = "/opt/airflow/dbt"
DBT_PROFILES_DIR = "/opt/airflow/dbt"

with DAG(
    dag_id="fraud_marts_dag",
    start_date=datetime(2025, 1, 1),
    schedule_interval="0 * * * *",  # раз в час (можно поменять)
    catchup=False,
    tags=["hw2", "dbt", "fraud"],
) as dag:

    dbt_run_cdm_dm = BashOperator(
        task_id="dbt_run_cdm_dm",
        bash_command=(
            f"dbt run --project-dir {DBT_PROJECT_DIR} "
            f"--profiles-dir {DBT_PROFILES_DIR} "
            f"--select cdm_fraud_cases dm_fraud_daily"
        ),
    )

    dbt_run_cdm_dm
