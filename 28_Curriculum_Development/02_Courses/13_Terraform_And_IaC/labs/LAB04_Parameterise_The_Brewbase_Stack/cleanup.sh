#!/usr/bin/env bash
# C13-LAB04 cleanup: destroys both stacks (separate state files), removes leftovers and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab04}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -d "$LAB_DIR" ] && [ -n "${TF:-}" ]; then
  for e in dev test; do
    if [ -f "$LAB_DIR/$e.tfstate" ]; then (cd "$LAB_DIR" && "$TF" destroy -auto-approve -input=false -var-file="$e.tfvars" -state="$e.tfstate" >/dev/null 2>&1) || true; fi
  done
fi
docker ps -aq --filter 'name=c13-lab04-' | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network ls --format '{{.Name}}' | grep '^c13-lab04-' | xargs -r docker network rm >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
if [ -n "$(docker ps -aq --filter 'name=c13-lab04-' 2>/dev/null)" ]; then echo "FAIL containers left behind"; exit 1; fi
echo "Cleaned up."
