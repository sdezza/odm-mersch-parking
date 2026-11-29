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
import logging
import time

import pendulum
import requests
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.sdk import dag, task

log = logging.getLogger(__name__)

BASE_URL = "https://pr-mobile-a.cfl.lu/OpenData/ParkAndRide/"
TIMEOUT_S = 15
# The API answers 403 when requests come too fast (seen on 2026-11-29: the
# first 3 sites returned 200, the next 5 got 403). Pace and retry politely.
HEADERS = {"User-Agent": "odm-mersch-parking/1.0 (open data collector)"}
PAUSE_S = 2.0
RETRY_STATUSES = {403, 429, 500, 502, 503, 504}
BACKOFF_S = (5, 15)
# Sites that must be collected for the run to succeed; the others are best effort
REQUIRED_IDS = {"FQMPE"}  # Mersch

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


def order_sites(sites):
    """Required sites first, so they are fetched before any throttling."""
    return sorted(sites, key=lambda site: site["id"] not in REQUIRED_IDS)


def get_json(session, url, sleep=time.sleep):
    """GET with retries on throttling and server errors."""
    for attempt, wait in enumerate((*BACKOFF_S, None)):
        r = session.get(url, timeout=TIMEOUT_S)
        if r.status_code in RETRY_STATUSES and wait is not None:
            log.warning("%s returned %s, retry %d in %ss", url, r.status_code, attempt + 1, wait)
            sleep(wait)
            continue
        r.raise_for_status()
        return r.json()


def check_outcome(collected, failures):
    """Fail only when a required site is missing or nothing was collected."""
    missing_required = REQUIRED_IDS - set(collected)
    if missing_required or not collected:
        raise RuntimeError(
            f"Required site(s) {sorted(missing_required)} not collected; failures: {failures}"
        )
    if failures:
        log.warning("%d optional site(s) skipped this run: %s", len(failures), failures)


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
        session.headers.update(HEADERS)
        sites = order_sites(_as_list(get_json(session, BASE_URL)))

        hook = PostgresHook(postgres_conn_id="odm_raw")
        collected, failures = [], []

        for site in sites:
            pr_id = site["id"]
            time.sleep(PAUSE_S)
            try:
                d = get_json(session, f"{BASE_URL}{pr_id}")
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
                collected.append(pr_id)
            except Exception as exc:  # keep collecting the other sites
                failures.append(f"{pr_id}: {exc}")

        check_outcome(collected, failures)

    fetch_and_store()


pr_occupancy_collect()
