#!/usr/bin/env bash
# C11-LAB21 reference solution: install rollout.sh, then run the good rollout and the bad rollout.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab21}"
cp "$LAB_SRC/files/solution/rollout.sh" "$LAB_DIR/rollout.sh"; chmod +x "$LAB_DIR/rollout.sh"
cd "$LAB_DIR"
python3 migrate.py app.db --upto 2        # expand only: both versions work afterwards
echo "-- good rollout under load --"
./run-k6.sh 60s > k6-good.log 2>&1 & K6=$!
sleep 3
./rollout.sh v2
wait "$K6" || true
echo "-- bad rollout --"
./rollout.sh v3-bad || echo "rollout stopped as expected (exit $?)"
