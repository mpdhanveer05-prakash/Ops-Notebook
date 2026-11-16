#!/usr/bin/env bash
# C12-LAB04 cleanup: removes only c12-lab04-* containers, the c12-lab04 images and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab04}"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  ids="$(docker ps -aq --filter 'name=c12-lab04-' 2>/dev/null || true)"
  if [ -n "$ids" ]; then
    # shellcheck disable=SC2086
    docker rm -f $ids >/dev/null
  fi
  docker image rm c12-lab04:shell c12-lab04:exec >/dev/null 2>&1 || true
fi
case "$LAB_DIR" in
  *c12-lab04) rm -rf "$LAB_DIR" ;;
  *) echo "refusing to delete $LAB_DIR (name must end in c12-lab04)" ;;
esac
find "$(dirname "${BASH_SOURCE[0]}")" -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true
echo "cleaned"
