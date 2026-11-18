#!/usr/bin/env bash
# C13-LAB05 setup: copies six broken configurations to ~/c13-lab05, runs them once and writes the "CI log" you start from.
# Fault 6 needs a real (failing) apply, so the state of f6_partial is created here.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab05}"
. "$HERE/files/lib.sh"
install_tools
find_tools
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR"
cp -a "$HERE/files/faults/." "$LAB_DIR/"

FAULTS="f1_cycle f2_foreach f3_constraints f4_lockfile f5_types f6_partial"
LOG="$LAB_DIR/ci.log"
{
  echo "CI log for the Brewbase platform repository (tool: $TF)"
  echo "Each section is one job. Nothing here has been fixed yet."
} > "$LOG"
for d in $FAULTS; do
  {
    echo
    echo "=================== job: $d ==================="
    cd "$LAB_DIR/$d"
    "$TF" init -input=false -no-color || echo "(init exit code $?)"
    if [ "$d" = "f6_partial" ]; then
      "$TF" apply -auto-approve -input=false -no-color || echo "(apply exit code $?)"
    else
      "$TF" plan -input=false -no-color || echo "(plan exit code $?)"
    fi
  } >> "$LOG" 2>&1 || true
done
cd "$LAB_DIR"
echo "Lab folder: $LAB_DIR  (tool: $TF)"
echo "Start from $LAB_DIR/ci.log. Fix each job's folder and write notes.md (one '## F1' .. '## F6' section per fault)."
