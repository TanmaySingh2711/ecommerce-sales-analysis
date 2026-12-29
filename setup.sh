#!/usr/bin/env bash
# Builds the project database. Options: bash setup.sh --help
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# On Windows, "python3" can be a link to the Microsoft Store, so test that it really runs
for python in python3 python; do
    if "$python" -c "import sys; sys.exit(sys.version_info < (3, 9))" >/dev/null 2>&1; then
        exec "$python" scripts/setup_database.py "$@"
    fi
done
echo "Python 3.9 or newer was not found." >&2
exit 1
