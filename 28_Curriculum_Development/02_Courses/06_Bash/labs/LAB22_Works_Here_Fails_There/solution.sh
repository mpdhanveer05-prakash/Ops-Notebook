#!/usr/bin/env bash
# C06-LAB22 reference solution: fix the five causes in the toolkit (not on the machine), release 1.0.0.
#   bash solution.sh
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo=${C06_LAB22_DIR:-$HOME/c06-lab22}/brewbase-ops

# 1 jq: declared in DEPENDENCIES and checked with need_cmd in bb-report-json.
# 2 hard-coded /home path: lib/config.sh finds etc/ops.conf relative to itself; BB_OPS_CONF overrides.
# 3 sed -i '' (BSD syntax) -> GNU sed -i; the README declares Linux with GNU tools.
# 4 gawk-only asorti -> portable awk plus sort(1), so mawk works.
# 5 bats helpers: make test fetches the pinned tags when tests/test_helper/ is missing.
cp -R "$here/files/fixes/." "$repo/"
chmod +x "$repo"/bin/*

git -C "$repo" add -A
git -C "$repo" commit -q -m "Make brewbase-ops work on clean machines; release 1.0.0"
git -C "$repo" tag -a v1.0.0 -m "brewbase-ops 1.0.0"
bash "$here/files/cleanroom.sh" "$repo"
