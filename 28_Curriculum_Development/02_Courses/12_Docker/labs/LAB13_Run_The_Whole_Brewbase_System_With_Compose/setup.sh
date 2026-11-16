#!/usr/bin/env bash
# C12-LAB13 setup: creates the working folder with the stand-in sources and a compose.yaml skeleton.
# Needs Docker Engine with the Compose v2 plugin on Linux. Not run on the authoring machine (no Docker there).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab13}"

docker compose version >/dev/null 2>&1 || { echo "Compose v2 not found: install the docker-compose-plugin (the old docker-compose v1 binary is retired)"; exit 1; }
mkdir -p "$LAB_DIR"
cp -r "$HERE/files/sim" "$HERE/files/web" "$LAB_DIR/"
cp "$HERE/files/compose_lint.py" "$LAB_DIR/"
if [ ! -f "$LAB_DIR/compose.yaml" ]; then
cat > "$LAB_DIR/compose.yaml" <<'YAML'
# TODO: write the Brewbase stack here (see the lab README).
# Sources are ready: ./sim (image for orders-api, inventory-api, worker, migrate) and ./web (nginx config and page).
name: brewbase
services: {}
YAML
fi
echo "Working folder ready: $LAB_DIR"
