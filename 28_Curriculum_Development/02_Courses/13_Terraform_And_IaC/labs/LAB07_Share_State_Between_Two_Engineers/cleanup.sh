#!/usr/bin/env bash
# C13-LAB07 cleanup: destroys both stacks (state lives in PostgreSQL), then removes PostgreSQL and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab07}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -n "${TF:-}" ] && docker exec c13-lab07-pg pg_isready -U postgres >/dev/null 2>&1; then
  for s in consumer network; do
    [ -d "$LAB_DIR/$s/.terraform" ] && (cd "$LAB_DIR/$s" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true
  done
fi
docker rm -f c13-lab07-web c13-lab07-pg >/dev/null 2>&1 || true
docker network rm c13-lab07-net >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
[ -z "$(docker ps -aq --filter 'name=c13-lab07-' 2>/dev/null)" ] && echo "Cleaned up." || { echo "FAIL containers left behind"; exit 1; }
