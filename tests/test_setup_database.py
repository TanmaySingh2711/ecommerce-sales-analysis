"""Tests for the setup. They need no MySQL server."""

from pathlib import Path

import pytest
import setup_database as setup

CHECK_SCRIPT = "13_verify_reuse_and_performance.sql"
HEADER = "check_no\tcheck_name\texpected\tfound\tresult"


def make_output(results):
    rows = [f"{number}\tSome check\t1\t1\t{result}" for number, result in enumerate(results, start=1)]
    return "\n".join([HEADER, *rows])


def test_all_checks_passed():
    assert setup.check_output(CHECK_SCRIPT, make_output(["PASS"] * 32)) == 32


@pytest.mark.parametrize("bad_result", ["FAIL", "UNEXPECTED"])
def test_one_bad_result_stops_the_setup(bad_result):
    with pytest.raises(setup.SetupError, match="failed"):
        setup.check_output(CHECK_SCRIPT, make_output(["PASS"] * 31 + [bad_result]))


@pytest.mark.parametrize("passed", [0, 31, 33])
def test_wrong_number_of_checks_stops_the_setup(passed):
    with pytest.raises(setup.SetupError, match="32 checks expected"):
        setup.check_output(CHECK_SCRIPT, make_output(["PASS"] * passed))


def test_load_warning_stops_the_setup():
    with pytest.raises(setup.SetupError, match="1 warning"):
        setup.check_output(setup.LOAD_SCRIPT, "Level\tCode\tMessage\nWarning\t1261\tRow 1")


def test_mysql_status_messages_are_not_counted():
    output = "Table\tOp\tMsg_type\tMsg_text\necommerce_sales.orders\tanalyze\tstatus\tOK"
    assert setup.check_output("12_index_performance.sql", output) == 0


def test_no_script_is_missing_and_every_check_script_exists():
    names = {script.name for script in setup.find_scripts()}
    assert len(names) == setup.SCRIPT_COUNT
    assert set(setup.EXPECTED_CHECKS) <= names


def test_every_script_that_can_fail_is_checked():
    for script in setup.find_scripts():
        text = script.read_text(encoding="utf-8")
        has_checks = "'FAIL'" in text or "'UNEXPECTED'" in text
        assert has_checks == (script.name in setup.EXPECTED_CHECKS), script.name


def test_folder_and_database_are_replaced():
    text = (setup.SQL_FOLDER / setup.LOAD_SCRIPT).read_text(encoding="utf-8")
    result = setup.prepare_sql(setup.LOAD_SCRIPT, text, "test_copy", Path("/home/user/project"))
    assert result.count("LOCAL INFILE '/home/user/project/data/") == 6
    assert "USE test_copy;" in result
    assert "ecommerce_sales" not in result


def test_cancelling_shows_a_short_message(monkeypatch):
    def cancel(options):
        raise KeyboardInterrupt

    monkeypatch.setattr(setup, "read_arguments", lambda: setup.argparse.Namespace(mysql=None))
    monkeypatch.setattr(setup, "find_mysql", cancel)
    with pytest.raises(SystemExit, match="SETUP CANCELLED"):
        setup.main()


@pytest.mark.parametrize("name", ["bad-name", "1abc", "x; DROP DATABASE y", "", "Upper"])
def test_unsafe_database_names_are_refused(name):
    with pytest.raises(SystemExit):
        setup.read_arguments(["--database", name])
