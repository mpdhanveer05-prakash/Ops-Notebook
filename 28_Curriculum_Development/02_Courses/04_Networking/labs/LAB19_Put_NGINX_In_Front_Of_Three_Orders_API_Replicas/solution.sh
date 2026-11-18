#!/usr/bin/env bash
# C04-LAB19 reference solution: install the finished NGINX configuration, test it, reload without downtime.
# Ubuntu 24.04 with Docker Engine and Compose v2. Run setup.sh first.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${LAB_DIR:-$HOME/c04-lab19}"
[[ -f "$work/compose.yaml" ]] || { echo "ERROR: $work not found; run setup.sh first" >&2; exit 1; }

cp "$here/files/solution/brewbase.conf" "$work/nginx/conf.d/brewbase.conf"
cd "$work"
docker compose up -d --quiet-pull             # make sure all three replicas are running
docker compose exec -T nginx nginx -t         # never reload a configuration that fails the test
docker compose exec -T nginx nginx -s reload  # new workers start, old ones finish their requests
sleep 2
echo "Reference configuration installed and NGINX reloaded."
