#!/usr/bin/env bash
# C10-LAB04 reference solution: runs eight simulations and writes results.csv and explanation.md.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab04}"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
[ -f "$LAB_DIR/sim.py" ] || bash "$HERE/setup.sh"
{
  echo "wip,batch,throughput,lead_time"
  for run in "1 1" "2 1" "4 1" "8 1" "24 1" "48 1" "12 6" "48 48"; do
    set -- $run
    "$PY" "$LAB_DIR/sim.py" --wip "$1" --batch "$2" --csv | tr -d '\r'
  done
} > "$LAB_DIR/results.csv"
cat > "$LAB_DIR/explanation.md" <<'EOT'
# What the runs show

With batch size 1, raising the WIP limit from 1 to 4 changes raises throughput from about 0.27 to about 0.63 changes per day, because with too little work in progress the stages sit idle waiting for the next change. Beyond a WIP limit of 4 throughput stops rising: the test stage is the bottleneck and it is already busy all the time. Extra work in progress only queues in front of it, so the lead time keeps growing, from about 6 days at a WIP limit of 4 to almost 40 days at a limit of 48, for exactly the same throughput.

Little's law explains the trend: average WIP equals throughput multiplied by lead time. When throughput is capped by the bottleneck, any increase in WIP must show up as a proportional increase in lead time, so the lead time rises with WIP. Limiting WIP is therefore the cheapest way to shorten lead time, as long as the limit is not set so low that the bottleneck starves.

Batch size works the same way. At a WIP limit of 48, a single batch of 48 changes lowered throughput and made the lead time of every change much longer than with batches of one, because each change waits for the whole batch at every stage and each batch pays the hand-off overhead. Small batches and a WIP limit just above the bottleneck's needs give the best lead time without losing throughput.
EOT
echo "Reference solution written to $LAB_DIR"
