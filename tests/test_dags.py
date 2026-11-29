"""DAG integrity and API mapping tests (run in CI, no database needed)."""

import json
from pathlib import Path

import pytest

DAGS_DIR = Path(__file__).parents[1] / "dags"
FIXTURES = Path(__file__).parent / "fixtures"


@pytest.fixture(scope="session")
def dagbag():
    from airflow.dag_processing.dagbag import DagBag

    return DagBag(dag_folder=str(DAGS_DIR))


def test_no_import_errors(dagbag):
    assert dagbag.import_errors == {}


def test_expected_dags(dagbag):
    assert {"pr_occupancy_collect", "odm_schema_setup"} <= set(dagbag.dag_ids)


def test_collect_schedule(dagbag):
    dag = dagbag.dags["pr_occupancy_collect"]
    assert dag.max_active_runs == 1
    assert not dag.catchup


def _load(name):
    return json.loads((FIXTURES / name).read_text())


def test_list_shape():
    from pr_occupancy_collect import _as_list

    sites = _as_list(_load("pr_list.json"))
    assert sites[0]["id"] == "FQMPE"
    with pytest.raises(ValueError):
        _as_list({"items": []})


def test_to_row_mersch():
    from pr_occupancy_collect import to_row

    row = to_row(_load("pr_detail_mersch.json"))
    assert row["pr_id"] == "FQMPE"
    assert row["total_capacity"] == 405
    assert row["free_spaces"] == 382
    # Ratio, consistent with the counts: (405 - 382) / 405
    assert row["occupancy_rate"] == pytest.approx(23 / 405)


def test_to_row_missing_field():
    from pr_occupancy_collect import to_row

    detail = _load("pr_detail_mersch.json")
    del detail["currentTotalFreeSpaces"]
    with pytest.raises(ValueError):
        to_row(detail)


class _Resp:
    def __init__(self, status, payload=None):
        self.status_code = status
        self._payload = payload

    def raise_for_status(self):
        if self.status_code >= 400:
            raise RuntimeError(f"HTTP {self.status_code}")

    def json(self):
        return self._payload


class _Session:
    def __init__(self, responses):
        self.responses = list(responses)
        self.calls = 0

    def get(self, url, timeout):
        self.calls += 1
        return self.responses.pop(0)


def test_get_json_retries_on_403():
    from pr_occupancy_collect import get_json

    session = _Session([_Resp(403), _Resp(200, {"id": "FQMPE"})])
    waits = []
    assert get_json(session, "u", sleep=waits.append) == {"id": "FQMPE"}
    assert session.calls == 2 and waits == [5]


def test_get_json_gives_up():
    from pr_occupancy_collect import get_json

    session = _Session([_Resp(403)] * 3)
    with pytest.raises(RuntimeError):
        get_json(session, "u", sleep=lambda s: None)
    assert session.calls == 3


def test_mersch_fetched_first():
    from pr_occupancy_collect import order_sites

    sites = [{"id": "RDWRW"}, {"id": "YAX3J"}, {"id": "FQMPE"}]
    assert order_sites(sites)[0]["id"] == "FQMPE"


def test_optional_failures_do_not_fail_run():
    from pr_occupancy_collect import check_outcome

    check_outcome(["FQMPE", "YAX3J"], ["P8K2N: 403"])


def test_missing_mersch_fails_run():
    from pr_occupancy_collect import check_outcome

    with pytest.raises(RuntimeError):
        check_outcome(["YAX3J"], ["FQMPE: 403"])
