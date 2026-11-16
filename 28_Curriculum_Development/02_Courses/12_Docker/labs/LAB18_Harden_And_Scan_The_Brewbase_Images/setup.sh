#!/usr/bin/env bash
# C12-LAB18 setup: working folder with the baseline (unhardened) stand-in service and a throw-away secret file.
set -euo pipefail

WORK="${LAB_DIR:-$HOME/c12-lab18}"
HERE="$(cd "$(dirname "$0")" && pwd)"

rm -rf "$WORK"
mkdir -p "$WORK/secrets" "$WORK/scans"
cp "$HERE/files/app/server.js" "$HERE/files/app/package.json" "$WORK/"
cp "$HERE/files/baseline/Dockerfile" "$HERE/files/baseline/compose.yaml" "$WORK/"
cp "$HERE/files/static_check.py" "$WORK/static_check.py"

# a random, local-only value that stands in for a database password; it never leaves this folder
head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$WORK/secrets/db_password.txt"
chmod 644 "$WORK/secrets/db_password.txt"

echo "setup: done. Working folder: $WORK"
echo "setup: harden $WORK/Dockerfile and $WORK/compose.yaml, then run check.sh"
