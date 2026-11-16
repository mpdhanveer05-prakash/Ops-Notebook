#!/usr/bin/env bash
# C12-LAB13 reference solution: installs the reference compose.yaml and starts the stack.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab13}"
[ -d "$LAB_DIR/sim" ] || { echo "run setup.sh first"; exit 1; }
cp "$HERE/files/solution_compose.yaml" "$LAB_DIR/compose.yaml"
cd "$LAB_DIR"
docker compose config -q
docker compose up -d --build
# Same effect as --wait, written out so it also works if your Compose version treats the finished migrate job as an error.
for _ in $(seq 1 90); do
  if [ "$(docker compose ps --format '{{.Health}}' | grep -vc '^healthy$')" -eq 0 ] && [ "$(docker compose ps -q | wc -l)" -ge 7 ]; then break; fi
  sleep 2
done
docker compose ps
