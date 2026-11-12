#!/usr/bin/env bash
# C02-LAB13 cleanup: remove the lab's brewbase-orders installation and the stray debug server, and restore your
# own earlier installation (from C02-LAB11) if setup.sh backed one up. Needs root. Verify: bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$here/files/install.sh" --remove
