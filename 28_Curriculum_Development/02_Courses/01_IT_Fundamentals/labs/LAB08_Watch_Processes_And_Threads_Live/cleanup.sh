#!/usr/bin/env bash
# C01-LAB08 cleanup: stop every lab process and remove ~/c01-lab08. Ubuntu 24.04, no sudo.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab08}"
PATTERN='c01lab08_(ticket_printer|supervisor|cpu_burner|memory_filler)'

pkill -KILL -f "$PATTERN" 2>/dev/null || true
sleep 1
case "$LAB_DIR" in
  "" | "/" | "$HOME" | "$HOME/")
    echo "cleanup: refusing to delete '$LAB_DIR'" >&2
    exit 1
    ;;
esac
rm -rf "$LAB_DIR"
echo "cleanup: lab processes stopped and $LAB_DIR removed"
