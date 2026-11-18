#!/usr/bin/env bash
# C11-LAB21 cleanup: stop the stack, remove images and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab21}"
if [ -d "$LAB_DIR" ]; then (cd "$LAB_DIR" && docker compose down -v --remove-orphans >/dev/null 2>&1); fi
docker rmi orders-api:v1 orders-api:v2 orders-api:v3-bad >/dev/null 2>&1
rm -rf "$LAB_DIR"
[ "${1:-}" = "--cleaned" ] || echo "cleaned $LAB_DIR"
if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$LAB_DIR" ] && ! docker ps -a --format '{{.Names}}' | grep -q '^c11lab21' && echo "PASS nothing left behind" || { echo "FAIL leftovers"; exit 1; }
fi
