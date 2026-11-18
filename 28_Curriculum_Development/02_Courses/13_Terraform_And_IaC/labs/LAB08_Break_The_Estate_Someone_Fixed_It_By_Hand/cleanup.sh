#!/usr/bin/env bash
# C13-LAB08 cleanup: destroys what is managed, removes the unmanaged leftovers (legacy network, cache volume) and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab08}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -n "${TF:-}" ] && [ -d "$LAB_DIR/env" ]; then (cd "$LAB_DIR/env" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
docker rm -f c13-lab08-web >/dev/null 2>&1 || true
docker network rm c13-lab08-net c13-lab08-legacy >/dev/null 2>&1 || true
docker volume rm c13-lab08-cache >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
if [ -n "$(docker ps -aq --filter 'name=c13-lab08-' 2>/dev/null)" ] || docker network ls --format '{{.Name}}' | grep -q '^c13-lab08-'; then echo "FAIL leftovers remain"; exit 1; fi
echo "Cleaned up."
