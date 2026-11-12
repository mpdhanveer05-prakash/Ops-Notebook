#!/usr/bin/env bash
# C06-LAB05 reference solution: copy the reference bb-logs and lib/common.sh into ~/c06-lab05.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab05"
mkdir -p "$work/lib"
install -m 0755 "$here/files/ref/bb-logs" "$work/bb-logs"
install -m 0644 "$here/files/ref/lib/common.sh" "$work/lib/common.sh"
echo "Reference bb-logs installed in $work"
