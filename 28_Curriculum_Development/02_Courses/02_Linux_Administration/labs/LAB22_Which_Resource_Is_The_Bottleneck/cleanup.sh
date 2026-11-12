#!/usr/bin/env bash
# C02-LAB22 cleanup: remove ~/lab22 and the lab swap file if setup.sh created one. sysstat collection, sysstat and
# stress-ng stay installed (P01's weekly resource report uses sar). Verify with: bash check.sh --cleaned
set -euo pipefail
swapfile=/var/tmp/lab22.swap
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
if [[ -e $swapfile ]]; then
  as_root swapoff "$swapfile" 2>/dev/null || true
  as_root rm -f "$swapfile"
fi
rm -rf "$HOME/lab22"
echo "C02-LAB22 removed. Check: bash check.sh --cleaned"
