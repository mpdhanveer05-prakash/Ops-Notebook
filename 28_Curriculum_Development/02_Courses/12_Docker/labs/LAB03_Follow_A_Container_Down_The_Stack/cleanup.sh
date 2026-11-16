#!/usr/bin/env bash
# C12-LAB03 cleanup: removes only containers named c12-lab03-* and the working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab03}"
if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then D=docker; else D="sudo docker"; fi
  ids="$($D ps -aq --filter 'name=c12-lab03-' 2>/dev/null || true)"
  if [ -n "$ids" ]; then
    # shellcheck disable=SC2086
    $D rm -f $ids >/dev/null
  fi
fi
case "$LAB_DIR" in
  *c12-lab03) rm -rf "$LAB_DIR" ;;
  *) echo "refusing to delete $LAB_DIR (name must end in c12-lab03)" ;;
esac
find "$(dirname "${BASH_SOURCE[0]}")" -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true
echo "cleaned"
