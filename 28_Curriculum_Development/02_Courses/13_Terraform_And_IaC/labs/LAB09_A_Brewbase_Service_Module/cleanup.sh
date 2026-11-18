#!/usr/bin/env bash
# C13-LAB09 cleanup: destroys the root stack, removes leftovers and the lab folder (including the module repository).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab09}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -n "${TF:-}" ] && [ -d "$LAB_DIR/root/.terraform" ]; then (cd "$LAB_DIR/root" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
docker ps -aq --filter 'name=c13-lab09-' | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network rm c13-lab09-net >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
[ -z "$(docker ps -aq --filter 'name=c13-lab09-' 2>/dev/null)" ] && echo "Cleaned up." || { echo "FAIL containers left behind"; exit 1; }
