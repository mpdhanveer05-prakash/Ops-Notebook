#!/usr/bin/env bash
# Fill the filesystem that holds DIR until df reports about PERCENT% used, by allocating one file DIR/fill.bin.
# Usage: sudo bash fill.sh DIR [PERCENT]      (default 95). Instant: fallocate reserves the blocks without writing.
set -euo pipefail
dir=${1:?usage: fill.sh DIR [PERCENT]}
pct=${2:-95}
read -r used avail < <(df -B1 --output=used,avail "$dir" | tail -n1)
# df's Use% is used / (used + avail): the root-reserved blocks are not counted as available.
target=$(( (used + avail) * pct / 100 ))
need=$(( target - used ))
if (( need <= 0 )); then echo "fill.sh: already at or above ${pct}%"; exit 0; fi
existing=$(stat -c %s "$dir/fill.bin" 2>/dev/null || echo 0)
fallocate -l $(( existing + need )) "$dir/fill.bin"
df -h "$dir"
