#!/usr/bin/env bash
# C12-LAB11 setup: starts orders-api (stand-in) and Valkey with three seeded faults.
# Needs Docker Engine on Linux. Not run on the authoring machine (no Docker there).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab11}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/api.py" "$LAB_DIR/api.py"

# remove leftovers of a previous run
docker rm -f c12l11-api c12l11-cache >/dev/null 2>&1 || true
docker network rm c12l11-back >/dev/null 2>&1 || true

docker network create c12l11-back >/dev/null
# Fault 3: Valkey listens only on 127.0.0.1 inside its own container.
# Fault 2: the container is called c12l11-cache and has no alias "cache", but the API asks for "cache".
docker run -d --name c12l11-cache --network c12l11-back valkey/valkey:8 valkey-server --bind 127.0.0.1 >/dev/null
# Fault 1: the API sits on the default bridge, the cache on c12l11-back.
# Published on every interface (-p 18080:3000): the learner must restrict it to localhost.
docker run -d --name c12l11-api -e CACHE_HOST=cache -p 18080:3000 \
  -v "$LAB_DIR/api.py:/app/api.py:ro" python:3.12-slim python -u /app/api.py >/dev/null
echo "Started c12l11-api (http://127.0.0.1:18080) and c12l11-cache. Open the README, task 1."
