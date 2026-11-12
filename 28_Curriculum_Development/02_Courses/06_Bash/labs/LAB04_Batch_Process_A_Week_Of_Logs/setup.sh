#!/usr/bin/env bash
# C06-LAB04 setup: generate a week of Brewbase logs in ~/c06-lab04/logs and copy the expected report.
# Re-running regenerates the logs and keeps your count-errors.sh.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab04"
mkdir -p "$work"
rm -rf "${work:?}/logs"
bash "$here/files/gen-logs.sh" "$work/logs"
cp "$here/files/expected-report.txt" "$work/expected-report.txt"
if [[ ! -f $work/count-errors.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# count-errors.sh - count ERROR lines per log file and in total (C06-LAB04)' '' >"$work/count-errors.sh"
  chmod +x "$work/count-errors.sh"
fi
echo "Logs in $work/logs:"
ls -l "$work/logs"
echo
echo "Write $work/count-errors.sh so that its output equals $work/expected-report.txt:"
echo "  diff <(~/c06-lab04/count-errors.sh ~/c06-lab04/logs) ~/c06-lab04/expected-report.txt && echo SAME"
echo "Then run: bash check.sh"
