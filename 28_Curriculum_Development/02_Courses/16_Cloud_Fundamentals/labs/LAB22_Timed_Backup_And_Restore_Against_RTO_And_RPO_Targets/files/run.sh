#!/usr/bin/env bash
# Run one disaster scenario against your current schedule.json, with every restore step timed.
#   bash run.sh volume-loss                 the database volume and its replica are lost at t=12599.75 s
#   bash run.sh bad-delete 8999.5           someone deletes shop 7's orders at t=9000 s; restore to the time you give
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$base/common.sh"
W=$(winpath "$base")
d() { "$PYTHON" "$base/drlab.py" --dir "$W" "$@"; }
scenario=${1:?usage: bash run.sh volume-loss | bash run.sh bad-delete SECONDS}
d simulate --scenario "$scenario"
if [[ $scenario == volume-loss ]]; then
  d restore
else
  d restore --to "${2:?give the restore time in seconds, for example 8999.5}"
fi
d verify --scenario "$scenario"
