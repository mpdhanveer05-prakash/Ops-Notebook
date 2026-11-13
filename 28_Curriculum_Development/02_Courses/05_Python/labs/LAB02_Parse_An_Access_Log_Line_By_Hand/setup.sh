#!/usr/bin/env bash
# C05-LAB02 setup: create ~/c05-lab02 with five NGINX access-log lines in lines.txt.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab02"
mkdir -p "$work"
cp "$here/files/lines.txt" "$work/lines.txt"
echo "Created $work/lines.txt ($(wc -l < "$work/lines.txt") lines). Write parse_line.py there."
