#!/usr/bin/env bash
# C10-LAB09 reference solution: run the reference calculator and write a short interpretation.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB09_DIR:-$HOME/c10-lab09}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
[[ -d $base/data ]] || { echo "run setup.sh first" >&2; exit 1; }
"$py" "$here/files/reference/dora.py" "$base/data" "$base/out"
cat > "$base/interpretation.md" <<'TXT'
# Brewbase delivery: what the last 90 days say

**orders-api** ships about ten times a week with a median commit-to-production time of roughly a day. Its change fail rate is
about one in twelve and failures are repaired in about an hour. The weekly trend is flat. Keep going; the next constraint is
probably the small share of changes that still need an unplanned fix.

**web** ships about twice a week but its median lead time is about ten days, so changes wait in a queue. Instability is low
on a small sample (26 deployments), so one failure moves the percentage a lot. Capability to improve: smaller batches.

**inventory-api** is the service whose instability is rising: the change fail rate is about 10 percent in the first half of the
window and about 34 percent in the second, and recovery takes hours rather than minutes. Deployment frequency alone would hide
this. Capability to improve: automated testing and monitoring of the deploy, then a rollback that does not need a new build.

These numbers describe each service against its own past. They are not a ranking of the teams.
TXT
