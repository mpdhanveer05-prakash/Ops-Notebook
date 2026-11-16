#!/usr/bin/env bash
# C12-LAB16 cleanup: removes the containers, the network and the working folder.
set -uo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab16}"

"$ENGINE" rm -f c12lab16-registry c12lab16-cache >/dev/null 2>&1 || true
"$ENGINE" network rm c12lab16 >/dev/null 2>&1 || true
rm -rf "$WORK"
echo "cleanup: done"
