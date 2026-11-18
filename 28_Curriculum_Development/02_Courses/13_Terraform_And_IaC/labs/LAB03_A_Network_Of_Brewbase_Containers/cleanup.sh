#!/usr/bin/env bash
# C13-LAB03 cleanup: destroys both stacks, removes leftovers and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab03}"
. "$HERE/files/lib.sh"
find_tools || true
for d in count foreach; do
  if [ -d "$LAB_DIR/$d" ] && [ -n "${TF:-}" ]; then (cd "$LAB_DIR/$d" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
done
docker ps -aq --filter 'name=c13-lab03-' | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network rm c13-lab03-net c13-lab03-count-net >/dev/null 2>&1 || true
docker volume rm c13-lab03-dbdata >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
if [ -n "$(docker ps -aq --filter 'name=c13-lab03-' 2>/dev/null)" ]; then echo "FAIL containers left behind"; exit 1; fi
echo "Cleaned up."
