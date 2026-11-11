#!/usr/bin/env bash
# C01-LAB09 cleanup: stop the optional ticker service and lab programs, then remove ~/c01-lab09.
# Ubuntu 24.04, no sudo.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab09}"

# The optional Part B service (only exists if you created it; errors are ignored).
systemctl --user stop c01lab09-ticker.service >/dev/null 2>&1 || true
systemctl --user reset-failed c01lab09-ticker.service >/dev/null 2>&1 || true
pkill -f 'apps/brew-(ticker|timer)' 2>/dev/null || true
sleep 1

case "$LAB_DIR" in
  "" | "/" | "$HOME" | "$HOME/") echo "cleanup: refusing to delete '$LAB_DIR'" >&2; exit 1 ;;
esac
rm -rf "$LAB_DIR"
echo "cleanup: lab programs stopped and $LAB_DIR removed"
