#!/usr/bin/env bash
# C06-LAB08 reference solution: install the reference switch-release.sh into ~/c06-lab08.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$HOME/c06-lab08"
install -m 0755 "$here/files/ref/switch-release.sh" "$HOME/c06-lab08/switch-release.sh"
echo "Reference switch-release.sh installed in $HOME/c06-lab08"
