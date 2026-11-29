"""Collect real-time occupancy of the CFL P+R car parks every 5 minutes.

Source: "Liste des P+R CFL" on data.public.lu (CFL open data API).
No public history of these values exists, so this DAG builds it:
each run stores one raw snapshot per P+R in raw.pr_occupancy.
"""

from datetime import datetime, timedelta, timezone
import json

import pendulum
import requests
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.sdk import dag, task

BASE_URL = "https://pr-mobile-a.cfl.lu/OpenData/ParkAndRide/"
TIMEOUT_S = 15


def _as_list(payload):
    """The list endpoint may return a bare array or a wrapped object."""
    if isinstance(payload, list):
        return payload
    for key in ("items", "data", "parkAndRides", "value"):
        if isinstance(payload, dict) and isinstance(payload.get(key), list):
            return payload[key]
    raise ValueError(f"Unexpected list payload: {str(payload)[:200]}")


@dag(
    dag_id="pr_occupancy_collect",
    schedule="*/5 * * * *",
    start_date=pendulum.datetime(2026, 11, 29, tz="UTC"),
    catchup=False,  # live API: past values cannot be fetched
    max_active_runs=1,
    is_paused_upon_creation=False,
    default_args={"retries": 2, "retry_delay": timedelta(seconds=30)},
    tags=["odm", "parking", "collect"],
)
def pr_occupancy_collect():

    @task
    def fetch_and_store():
        collected_at = datetime.now(timezone.utc).replace(second=0, microsecond=0)
        sites = _as_list(requests.get(BASE_URL, timeout=TIMEOUT_S).json())

        hook = PostgresHook(postgres_conn_id="odm_raw")
        failures = []

        for site in sites:
            pr_id = site["id"]
            try:
                r = requests.get(f"{BASE_URL}{pr_id}", timeout=TIMEOUT_S)
                r.raise_for_status()
                d = r.json()
                hook.run(
                    """
                    INSERT INTO raw.pr_occupancy
                      (collected_at, pr_id, pr_name, total_capacity,
                       free_spaces, occupancy_rate, payload)
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (collected_at, pr_id) DO NOTHING
                    """,
                    parameters=(
                        collected_at,
                        pr_id,
                        d.get("name"),
                        d.get("totalCapacity"),
                        d.get("currentTotalFreeSpaces"),
                        d.get("currentTotalOccupancy"),
                        json.dumps(d),
                    ),
                )
            except Exception as exc:  # keep collecting the other sites
                failures.append(f"{pr_id}: {exc}")

        if failures:
            # Mark the run as failed so gaps are visible in the UI
            raise RuntimeError(f"{len(failures)} site(s) failed: {failures}")

    fetch_and_store()


pr_occupancy_collect()
