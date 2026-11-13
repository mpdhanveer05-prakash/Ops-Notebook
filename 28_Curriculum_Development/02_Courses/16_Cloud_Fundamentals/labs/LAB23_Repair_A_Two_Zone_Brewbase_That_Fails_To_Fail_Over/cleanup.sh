#!/usr/bin/env bash
# C16-LAB23 cleanup: stop every process the lab started and remove the working directory.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB23_DIR:-$HOME/c16-lab23}
source "$here/files/common.sh"
if [[ -d $base ]]; then
  mc stack down --dir "$(winpath "$base")" || true
  sleep 1
  rm -rf "$base"
fi
echo "removed $base"
