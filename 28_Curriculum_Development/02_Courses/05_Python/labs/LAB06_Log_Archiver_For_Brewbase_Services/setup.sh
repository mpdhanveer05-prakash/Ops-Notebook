#!/usr/bin/env bash
# C05-LAB06 setup: create ~/c05-lab06/logs (3 services x 15 daily logs with real ages) to practise on.
# Re-running recreates logs/ from scratch; archive_logs.py is kept.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab06"
PY="${PYTHON:-python3}"
mkdir -p "$work"
rm -rf "$work/logs"
"$PY" "$here/files/make_logs.py" "$work/logs" "$work/manifest.json"
echo "Created $work/logs:"
(cd "$work/logs" && ls -d -- */ && ls orders-api | head -n 3 && echo "...")
