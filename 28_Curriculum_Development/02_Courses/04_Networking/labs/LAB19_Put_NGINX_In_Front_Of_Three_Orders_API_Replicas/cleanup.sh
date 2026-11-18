#!/usr/bin/env bash
# C04-LAB19 cleanup: stop and remove the lab containers and network, then delete ~/c04-lab19.
# Ubuntu 24.04. Afterwards "bash check.sh --cleaned" should print only PASS lines.
set -euo pipefail
work="${LAB_DIR:-$HOME/c04-lab19}"
if [[ -f "$work/compose.yaml" ]]; then
  docker compose -f "$work/compose.yaml" down --remove-orphans --timeout 5
fi
case "$work" in "" | / | "$HOME" | "$HOME/") echo "ERROR: refusing to delete '$work'" >&2; exit 1 ;; esac
rm -rf -- "$work"
echo "Removed the c04-lab19 containers, network and $work (images are kept; remove them with docker image rm if you wish)."
