"""Collect real-time occupancy of the CFL P+R car parks every 5 minutes.

Source: "Liste des P+R CFL" on data.public.lu (CFL open data API).
No public history of these values exists, so this DAG builds it:
each run stores one raw snapshot per P+R in raw.pr_occupancy.

API shape (checked against the live API on 2026-11-29):
  GET /OpenData/ParkAndRide/      -> bare JSON array of sites (id, name,
                                     address, totalCapacity, wgS84Coordinate)
  GET /OpenData/ParkAndRide/{id}  -> one site with live values:
      currentTotalFreeSpaces  count of free spaces
      currentTotalOccupancy   ratio 0..1 (occupied / totalCapacity)
      plus PMR and e-car capacity, free spaces and occupancy.
Cleaned columns and the Mersch filter live in the staging views
(dags/sql/staging.sql).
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
    """The list endpoint returns a bare JSON array of sites."""
    if not isinstance(payload, list):
        raise ValueError(f"Unexpected list payload: {str(payload)[:200]}")
    return payload


def to_row(detail):
    """Map one detail payload to the raw.pr_occupancy typed columns.

    Raises ValueError when a required field is missing, so a silent API
    change shows up as a failed run instead of NULL columns.
    """
    missing = [
        k
        for k in ("id", "totalCapacity", "currentTotalFreeSpaces", "currentTotalOccupancy")
        if detail.get(k) is None
    ]
    if missing:
        raise ValueError(f"Missing fields {missing} in {str(detail)[:200]}")
    return {
        "pr_id": detail["id"],
        "pr_name": detail.get("name"),
        "total_capacity": int(detail["totalCapacity"]),
        "free_spaces": int(detail["currentTotalFreeSpaces"]),
        # Ratio 0..1, not a percentage and not a count
        "occupancy_rate": float(detail["currentTotalOccupancy"]),
    }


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
        session = requests.Session()
        resp = session.get(BASE_URL, timeout=TIMEOUT_S)
        resp.raise_for_status()
        sites = _as_list(resp.json())

        hook = PostgresHook(postgres_conn_id="odm_raw")
        failures = []

        for site in sites:
            pr_id = site["id"]
            try:
                r = session.get(f"{BASE_URL}{pr_id}", timeout=TIMEOUT_S)
                r.raise_for_status()
                d = r.json()
                row = to_row(d)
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
                        row["pr_id"],
                        row["pr_name"],
                        row["total_capacity"],
                        row["free_spaces"],
                        row["occupancy_rate"],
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
