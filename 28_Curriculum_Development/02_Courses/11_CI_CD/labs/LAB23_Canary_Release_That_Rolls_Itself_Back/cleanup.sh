#!/usr/bin/env bash
# C11-LAB23 cleanup.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab23}"
docker stop c11-k6 >/dev/null 2>&1
if [ -d "$LAB_DIR" ]; then (cd "$LAB_DIR" && docker compose --profile canary down -v --remove-orphans >/dev/null 2>&1); fi
docker rmi orders-api:v1 orders-api:v2 orders-api:v3-slow >/dev/null 2>&1
rm -rf "$LAB_DIR"
if [ "${1:-}" = "--cleaned" ]; then
  if [ ! -d "$LAB_DIR" ] && ! docker ps -a --format '{{.Names}}' | grep -Eq '^(c11lab23|c11-k6)'; then echo "PASS nothing left behind"; else echo "FAIL leftovers"; exit 1; fi
else
  echo "cleaned $LAB_DIR"
fi
