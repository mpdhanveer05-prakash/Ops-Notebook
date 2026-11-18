#!/usr/bin/env bash
# C11-LAB22 reference solution: install the finished script, release v2 under load, roll back, then try the bad build.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab22}"
cp "$LAB_SRC/files/solution/bluegreen.sh" "$LAB_DIR/bluegreen.sh"; chmod +x "$LAB_DIR/bluegreen.sh"
cd "$LAB_DIR"
./run-k6.sh 60s > k6-solution.log 2>&1 & K6=$!
sleep 3
./bluegreen.sh release v2
sleep 5
./bluegreen.sh rollback
wait "$K6" || true
./bluegreen.sh release v3-bad || echo "release refused as expected"
