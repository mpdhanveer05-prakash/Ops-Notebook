#!/usr/bin/env bash
# C13-LAB05 cleanup: destroys anything still applied in the six folders and deletes the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab05}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -n "${TF:-}" ]; then
  for d in f1_cycle f2_foreach f3_constraints f4_lockfile f5_types f6_partial; do
    [ -d "$LAB_DIR/$d" ] && (cd "$LAB_DIR/$d" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true
  done
fi
rm -rf "$LAB_DIR"
[ ! -e "$LAB_DIR" ] && echo "Cleaned up." || { echo "FAIL $LAB_DIR still exists"; exit 1; }
