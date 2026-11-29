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
