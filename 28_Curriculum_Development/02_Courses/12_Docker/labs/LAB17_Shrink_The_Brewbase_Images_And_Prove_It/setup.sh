#!/usr/bin/env bash
# C12-LAB17 setup: working folder with the stand-in service, the baseline Dockerfile and the measuring script.
# Needs docker (or ENGINE=podman) on Linux. Not run against a real engine yet.
set -euo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab17}"
HERE="$(cd "$(dirname "$0")" && pwd)"

command -v "$ENGINE" >/dev/null || { echo "setup: '$ENGINE' is required" >&2; exit 2; }
command -v curl >/dev/null || { echo "setup: 'curl' is required" >&2; exit 2; }

rm -rf "$WORK"
mkdir -p "$WORK/dockerfiles"
cp -r "$HERE/files/app" "$WORK/app"
cp "$HERE/files/Dockerfile.baseline" "$WORK/dockerfiles/Dockerfile.baseline"
cp "$HERE/files/measure.sh" "$WORK/measure.sh"
chmod +x "$WORK/measure.sh"
echo "variant,base_image,size_bytes,layers,cve_critical,cve_high,pull_ms,start_ms,health" > "$WORK/results.csv"

echo "setup: done. Working folder: $WORK"
echo "setup: measure the baseline first:  bash $WORK/measure.sh baseline node:22"
