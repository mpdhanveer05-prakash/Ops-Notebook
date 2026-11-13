#!/usr/bin/env bash
# C05-LAB13 cleanup: stop the mock and delete ~/c05-lab13.  Verify with: bash check.sh --cleaned
set -euo pipefail
work="$HOME/c05-lab13"
if [[ -f $work/mock.pid ]]; then kill "$(cat "$work/mock.pid")" 2> /dev/null || true; fi
rm -rf "${HOME:?}/c05-lab13"
echo "C05-LAB13 removed ~/c05-lab13"
