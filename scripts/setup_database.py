"""Build the whole database by running sql/01 to sql/13 in order.

Every script runs through the mysql command line client. The setup stops when a
script has an error, when a check shows FAIL or UNEXPECTED, or when a check is missing.

It never changes an existing database. If the database name is taken, it stops.
The password is asked for when the script starts and is never saved.

Run from the project folder:  python scripts/setup_database.py
Only the Python standard library is used.
"""

import argparse
import getpass
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT_FOLDER = Path(__file__).resolve().parent.parent
SQL_FOLDER = PROJECT_FOLDER / "sql"
DEFAULT_DATABASE = "ecommerce_sales"
PATH_PLACEHOLDER = "C:/path/to/ecommerce-sales-analysis"
SCRIPT_COUNT = 13
LOAD_SCRIPT = "02_load_staging_data.sql"

# How many checks each script must pass. A lower number means that a check did not run.
EXPECTED_CHECKS = {
    "03_verify_load.sql": 41,
    "04_profile_staging_data.sql": 33,
    "07_verify_clean_data.sql": 74,
    "10_verify_analysis.sql": 35,
    "13_verify_reuse_and_performance.sql": 32,
}


class SetupError(Exception):
    """A problem that must stop the setup."""


def find_scripts():
    scripts = sorted(SQL_FOLDER.glob("[0-9][0-9]_*.sql"))
    numbers = [int(script.name[:2]) for script in scripts]
    if numbers != list(range(1, SCRIPT_COUNT + 1)):
        raise SetupError(f"Expected scripts 01 to {SCRIPT_COUNT} in {SQL_FOLDER}, found {numbers}")
    return scripts


def prepare_sql(name, text, database, project_folder=PROJECT_FOLDER):
    """Put the real folder and database name into the text. The file is not changed."""
    if name == LOAD_SCRIPT:
        if PATH_PLACEHOLDER not in text:
            raise SetupError(f"{name} does not contain {PATH_PLACEHOLDER}")
        folder = project_folder.as_posix().replace("'", "''")
        text = text.replace(PATH_PLACEHOLDER, folder)
    return re.sub(rf"\b{DEFAULT_DATABASE}\b", database, text)


def check_output(name, output):
    """Read the results of one script. Return the number of passed checks.

    mysql ends without an error when a check says FAIL, so the text must be read.
    """
    rows = [line.split("\t") for line in output.splitlines()]
    failed = [row for row in rows if row[-1] in ("FAIL", "UNEXPECTED")]
    if failed:
        details = "\n".join("  " + " | ".join(row) for row in failed)
        raise SetupError(f"{name}: {len(failed)} check(s) failed\n{details}")

    if name == LOAD_SCRIPT:
        warnings = [row for row in rows if row[0] in ("Warning", "Error")]
        if warnings:
            raise SetupError(f"{name}: the CSV files loaded with {len(warnings)} warning(s)")

    if name not in EXPECTED_CHECKS:
        return 0  # MySQL messages such as "OK" from ANALYZE TABLE are not checks
    passed = sum(row[-1] in ("PASS", "OK") for row in rows)
    expected = EXPECTED_CHECKS[name]
    if passed != expected:
        raise SetupError(f"{name}: {expected} checks expected, but {passed} ran")
    return passed


def find_mysql(given_path):
    if given_path:
        if not Path(given_path).is_file():
            raise SetupError(f"mysql was not found at {given_path}")
        return given_path
    on_path = shutil.which("mysql")
    if on_path:
        return on_path
    program_files = Path(os.environ.get("PROGRAMFILES", "C:/Program Files"))
    installed = sorted(program_files.glob("MySQL/MySQL Server 8.*/bin/mysql.exe"))
    if installed:
        return str(installed[0])
    raise SetupError("The mysql program was not found. Give its location with --mysql")


class MySQL:
    def __init__(self, program, host, port, user, password):
        self.command = [
            program, f"--host={host}", f"--port={port}", f"--user={user}", "--protocol=TCP",
            "--default-character-set=utf8mb4", "--local-infile=1", "--batch",
        ]
        # The environment keeps the password out of the command line and out of files
        self.environment = {**os.environ, "MYSQL_PWD": password}

    def run(self, sql, *options):
        result = subprocess.run(
            [*self.command, *options],
            input=sql.encode("utf-8"),
            env=self.environment,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise SetupError(result.stderr.decode("utf-8", "replace").strip())
        return result.stdout.decode("utf-8", "replace")

    def value(self, sql):
        return self.run(sql, "--skip-column-names").strip()


def build(mysql, database):
    version = mysql.value("SELECT VERSION();")
    if not version.startswith("8."):
        raise SetupError(f"MySQL 8 is needed, but the server is {version}")
    print(f"Connected to MySQL {version}")

    found = mysql.value(
        f"SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME = '{database}';"
    )
    if found != "0":
        raise SetupError(
            f"The database {database} already exists, so nothing was changed.\n"
            "Use --database with another name to build a second copy."
        )

    old_local_infile = mysql.value("SELECT @@GLOBAL.local_infile;")
    total = 0
    try:
        if old_local_infile == "0":
            mysql.run("SET GLOBAL local_infile = 1;")
        for script in find_scripts():
            sql = prepare_sql(script.name, script.read_text(encoding="utf-8"), database)
            try:
                passed = check_output(script.name, mysql.run(sql))
            except SetupError as error:
                raise SetupError(
                    f"Stopped at {script.name}\n{error}\n"
                    f"The database {database} is not complete. Delete it before you try again."
                ) from error
            total += passed
            print(f"  {script.name:<42}{f'{passed} checks passed' if passed else 'done'}")
    finally:
        if old_local_infile == "0":
            mysql.run("SET GLOBAL local_infile = 0;")
    return total


def read_arguments(arguments=None):
    parser = argparse.ArgumentParser(description="Build the project database in MySQL 8.")
    parser.add_argument("--database", default=DEFAULT_DATABASE, help="name of the new database")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=3306)
    parser.add_argument("--user", default="root")
    parser.add_argument("--mysql", help="location of the mysql program, if it is not found")
    options = parser.parse_args(arguments)
    if not re.fullmatch(r"[a-z][a-z0-9_]{0,63}", options.database):
        parser.error("--database may contain only a-z, 0-9 and _, and must start with a letter")
    return options


def main():
    options = read_arguments()
    try:
        program = find_mysql(options.mysql)
        password = os.environ.get("MYSQL_PWD")
        if password is None:
            password = getpass.getpass(f"MySQL password for {options.user}: ")
        mysql = MySQL(program, options.host, options.port, options.user, password)
        total = build(mysql, options.database)
    except SetupError as error:
        sys.exit(f"\nSETUP FAILED\n{error}")
    except KeyboardInterrupt:
        sys.exit("\nSETUP CANCELLED. If a new database was created, delete it before you try again.")
    print(f"\nThe database {options.database} is ready. All {total} checks passed.")


if __name__ == "__main__":
    main()
