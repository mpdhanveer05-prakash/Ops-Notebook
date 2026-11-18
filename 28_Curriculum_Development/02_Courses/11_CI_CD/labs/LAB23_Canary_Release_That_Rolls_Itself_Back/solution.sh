#!/usr/bin/env bash
# C11-LAB23 reference solution: install canary.sh, release the good version, then the slow one, under load.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab23}"
cp "$LAB_SRC/files/solution/canary.sh" "$LAB_DIR/canary.sh"; chmod +x "$LAB_DIR/canary.sh"
cd "$LAB_DIR"
RATE=80 K6_NAME=c11-k6 ./run-k6.sh 900s > k6.log 2>&1 &
sleep 25
./canary.sh release v2 | tee canary-good.log
./canary.sh release v3-slow | tee canary-bad.log || echo "canary aborted as expected"
docker stop c11-k6 >/dev/null 2>&1 || true
