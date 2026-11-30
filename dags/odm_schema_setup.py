"""Create or update the staging and analysis views (dags/sql/*.sql).

initdb/ only runs on an empty Postgres volume, so schema changes made after
the first start are applied here. The SQL is idempotent: this DAG runs once
when it appears, and can be re-triggered by hand after a git pull.
"""

from pathlib import Path

import pendulum
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.sdk import dag, task

SQL_DIR = Path(__file__).parent / "sql"
# Applied in this order: analysis views read the staging views
SQL_FILES = ("staging.sql", "analysis.sql")


@dag(
    dag_id="odm_schema_setup",
    schedule="@once",
    start_date=pendulum.datetime(2026, 11, 29, tz="UTC"),
    catchup=False,
    is_paused_upon_creation=False,
    tags=["odm", "schema"],
)
def odm_schema_setup():

    @task
    def apply_staging_sql():
        hook = PostgresHook(postgres_conn_id="odm_raw")
        for name in SQL_FILES:
            hook.run((SQL_DIR / name).read_text())

    apply_staging_sql()


odm_schema_setup()
