#!/usr/bin/env bash
# C01-LAB09 setup: install four small Brewbase apps in ~/c01-lab09, then break each one.
# Ubuntu 24.04. No sudo needed. Running it again resets the lab to the broken start.
# Spoiler warning for learners: this file shows exactly what is broken.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab09}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

case "$LAB_DIR" in
  "" | "/" | "$HOME" | "$HOME/") echo "setup: refusing to use '$LAB_DIR'" >&2; exit 1 ;;
esac
command -v python3 >/dev/null 2>&1 || { echo "setup: python3 is required but not installed" >&2; exit 1; }

# Fresh copy of the healthy apps.
pkill -f 'apps/brew-(ticker|timer)' 2>/dev/null || true
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/downloads"
cp -R "$HERE/files/." "$LAB_DIR/"
rm -f "$LAB_DIR/fixes_template.txt"
cp "$HERE/files/fixes_template.txt" "$LAB_DIR/fixes.txt"
chmod 755 "$LAB_DIR/start-shop.sh" "$LAB_DIR/apps/menu-board" "$LAB_DIR/apps/stock-report" \
  "$LAB_DIR/apps/open-shop" "$LAB_DIR/apps/price-list" "$LAB_DIR/apps/brew-ticker"
# A real compiled program for Part A: a copy of the system's 'sleep' command under a new name.
cp "$(command -v sleep)" "$LAB_DIR/apps/brew-timer"

# Fault 1: menu-board's first line names a Python runtime that does not exist on this machine.
sed -i '1s|.*|#!/opt/brewbase/python3.9/bin/python3|' "$LAB_DIR/apps/menu-board"
# Fault 2: stock-report's library was delivered to downloads/ instead of apps/lib/.
mv "$LAB_DIR/apps/lib/brewcalc.py" "$LAB_DIR/downloads/brewcalc.py"
# Fault 3: open-shop has lost its execute permission.
chmod 644 "$LAB_DIR/apps/open-shop"
# Fault 4: start-shop.sh runs price-list from the wrong working directory.
sed -i 's|^run_app price-list      "\$APPS"|run_app price-list      "$LAB"|' "$LAB_DIR/start-shop.sh"

# Make sure every fault is really in place.
head -n 1 "$LAB_DIR/apps/menu-board" | grep -q '/opt/brewbase/python3.9' || { echo "setup: fault 1 not injected" >&2; exit 1; }
[ ! -e "$LAB_DIR/apps/lib/brewcalc.py" ] || { echo "setup: fault 2 not injected" >&2; exit 1; }
[ ! -x "$LAB_DIR/apps/open-shop" ] || { echo "setup: fault 3 not injected" >&2; exit 1; }
grep -q '^run_app price-list      "\$LAB"' "$LAB_DIR/start-shop.sh" || { echo "setup: fault 4 not injected" >&2; exit 1; }

echo "setup: Brewbase apps installed in $LAB_DIR. Run: cd $LAB_DIR && ./start-shop.sh"
