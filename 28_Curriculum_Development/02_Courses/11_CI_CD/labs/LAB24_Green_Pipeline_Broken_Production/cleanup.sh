#!/usr/bin/env bash
# C11-LAB24 cleanup.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab24}"
if [ -d "$LAB_DIR" ]; then (cd "$LAB_DIR" && docker compose down -v --remove-orphans >/dev/null 2>&1); fi
for t in v1 v2 v3 v3-bad stable; do docker rmi "orders-api:$t" "localhost:5000/orders-api:$t" >/dev/null 2>&1; done
rm -rf "$LAB_DIR"
if [ "${1:-}" = "--cleaned" ]; then
  if [ ! -d "$LAB_DIR" ] && ! docker ps -a --format '{{.Names}}' | grep -q '^c11lab24'; then echo "PASS nothing left behind"; else echo "FAIL leftovers"; exit 1; fi
else
  echo "cleaned $LAB_DIR"
fi
