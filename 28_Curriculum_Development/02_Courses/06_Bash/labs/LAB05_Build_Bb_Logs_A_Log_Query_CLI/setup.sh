#!/usr/bin/env bash
# C06-LAB05 setup: create ~/c06-lab05 with sample logs, an empty lib/common.sh and a starter bb-logs.
# Re-running regenerates the logs and keeps your scripts.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab05"
mkdir -p "$work/lib"
rm -rf "${work:?}/logs"
bash "$here/files/gen-logs.sh" "$work/logs"
if [[ ! -f $work/lib/common.sh ]]; then
  printf '%s\n' '# shellcheck shell=bash' '# lib/common.sh - helpers shared by the bb-* tools. Source it; do not run it.' >"$work/lib/common.sh"
fi
if [[ ! -f $work/bb-logs ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# bb-logs - query Brewbase log files by date, level and service (C06-LAB05)' '' >"$work/bb-logs"
  chmod +x "$work/bb-logs"
fi
ls -l "$work" "$work/logs"
echo
echo "Build $work/bb-logs and $work/lib/common.sh (README, 'The specification'), then run: bash check.sh"
