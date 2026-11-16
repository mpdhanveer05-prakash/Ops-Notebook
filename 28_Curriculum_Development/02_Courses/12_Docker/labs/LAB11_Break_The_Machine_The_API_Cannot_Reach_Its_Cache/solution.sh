#!/usr/bin/env bash
# C12-LAB11 reference solution: one network, a resolvable alias, a reachable Valkey, API on localhost only.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab11}"
[ -f "$LAB_DIR/api.py" ] || { echo "run setup.sh first"; exit 1; }
docker rm -f c12l11-api c12l11-cache >/dev/null 2>&1 || true
docker run -d --name c12l11-cache --network c12l11-back --network-alias cache \
  valkey/valkey:8 valkey-server --bind 0.0.0.0 >/dev/null
docker run -d --name c12l11-api --network c12l11-back -e CACHE_HOST=cache -p 127.0.0.1:18080:3000 \
  -v "$LAB_DIR/api.py:/app/api.py:ro" python:3.12-slim python -u /app/api.py >/dev/null
for _ in $(seq 1 30); do
  curl -fsS -m 2 http://127.0.0.1:18080/readyz >/dev/null 2>&1 && break
  sleep 1
done
curl -sS -m 2 http://127.0.0.1:18080/readyz; echo
