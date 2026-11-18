#!/usr/bin/env bash
# C13-LAB06 cleanup: destroys both stacks, removes leftovers and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab06}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -n "${TF:-}" ] && [ -d "$LAB_DIR/stack" ]; then (cd "$LAB_DIR/stack" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
if have tofu && [ -d "$LAB_DIR/enc" ]; then (cd "$LAB_DIR/enc" && tofu destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
docker ps -aq --filter 'name=c13-lab06-' | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network rm c13-lab06-net >/dev/null 2>&1 || true
docker volume rm c13-lab06-data >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
[ -z "$(docker ps -aq --filter 'name=c13-lab06-' 2>/dev/null)" ] && echo "Cleaned up." || { echo "FAIL containers left behind"; exit 1; }
