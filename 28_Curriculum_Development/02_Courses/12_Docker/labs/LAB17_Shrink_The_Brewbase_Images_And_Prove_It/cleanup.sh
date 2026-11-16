#!/usr/bin/env bash
# C12-LAB17 cleanup: removes the lab images and the working folder (base images stay in your cache).
set -uo pipefail
ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab17}"

for c in $("$ENGINE" ps -aq --filter 'name=c12lab17-' 2>/dev/null || true); do "$ENGINE" rm -f "$c" >/dev/null 2>&1 || true; done
for i in $("$ENGINE" image ls -q 'c12lab17/orders-api' 2>/dev/null || true); do "$ENGINE" image rm -f "$i" >/dev/null 2>&1 || true; done
rm -rf "$WORK"
echo "cleanup: done"
