"""Tests for the data generator. The files are written to a temporary folder."""

import generate_data
import pytest

EXPECTED_ROWS = {
    "customers": 2030,
    "categories": 8,
    "products": 120,
    "orders": 10060,
    "order_items": 21270,
    "payments": 9800,
}


@pytest.fixture(scope="module")
def generated(tmp_path_factory):
    committed = generate_data.OUTPUT_FOLDER
    folder = tmp_path_factory.mktemp("raw")
    with pytest.MonkeyPatch.context() as patch:
        patch.setattr(generate_data, "OUTPUT_FOLDER", folder)
        generate_data.main()
        yield {"folder": folder, "committed": committed, "data": generate_data.read_files()}


@pytest.mark.parametrize("table", EXPECTED_ROWS)
def test_files_match_the_committed_files(generated, table):
    new_file = (generated["folder"] / f"{table}.csv").read_bytes()
    assert new_file == (generated["committed"] / f"{table}.csv").read_bytes()


def test_row_counts(generated):
    assert {table: len(rows) for table, rows in generated["data"].items()} == EXPECTED_ROWS


def test_every_planned_problem_is_present(generated):
    assert len(generate_data.PROBLEMS) == 18
    assert generate_data.count_problems(generated["data"]) == generate_data.PROBLEMS


def test_emails_are_not_real(generated):
    assert all(c["email"].endswith("@example.com") for c in generated["data"]["customers"])


def test_broken_rule_stops_the_script():
    with pytest.raises(SystemExit, match="STOPPED: a rule"):
        generate_data.require(False, "a rule")
