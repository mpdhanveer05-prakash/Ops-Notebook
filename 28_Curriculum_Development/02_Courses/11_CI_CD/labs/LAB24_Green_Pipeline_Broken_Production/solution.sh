#!/usr/bin/env bash
# C11-LAB24 reference solution: install the four fixes and recreate the router.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab24}"
S="$LAB_SRC/files/solution"
cp "$S/pipeline/"*.sh "$LAB_DIR/pipeline/"
cp "$S/compose.yaml" "$LAB_DIR/compose.yaml"                       # fault A: directory mount, no single-file mount
cp "$S/nginx/main/nginx.conf" "$LAB_DIR/nginx/main/nginx.conf"     # fault B: worker_shutdown_timeout
cp "$S/nginx/conf.d/active.conf" "$LAB_DIR/nginx/conf.d/active.conf"
rm -f "$LAB_DIR/nginx/active.conf"
chmod +x "$LAB_DIR"/pipeline/*.sh
cd "$LAB_DIR"
docker compose up -d --force-recreate nginx
for _ in $(seq 1 30); do curl -fs -o /dev/null http://127.0.0.1:8080/version && break; sleep 1; done
echo "fixes installed: A directory mount and nginx -t gate, B worker_shutdown_timeout, C full analysis, D immutable tags and digest rollback"
