#!/usr/bin/env bash
# C01-LAB18 cleanup: remove brewbase-mini v2 completely (service, files, data disk, user) and turn guest
# networking back on if a fault left it off. Uses sudo. Verify with: bash check.sh --cleaned
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sudo bash "$here/../_shared/brewbase-mini/v2/uninstall.sh"
