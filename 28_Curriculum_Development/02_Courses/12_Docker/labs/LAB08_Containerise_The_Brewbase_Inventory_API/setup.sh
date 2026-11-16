#!/usr/bin/env bash
# C12-LAB08 setup: copy the stand-in inventory-api, create a dummy feed token and a results template.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab08}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LAB_DIR"
rm -rf "$LAB_DIR/inventory-api"
cp -r "$HERE/files/inventory-api" "$LAB_DIR/inventory-api"
# Dummy value standing in for a private NuGet feed token. It is not a real credential.
printf 'lab-only-not-a-real-token-4f2a\n' > "$LAB_DIR/inventory-api/feed_token.txt"
cat > "$LAB_DIR/results.csv" <<'CSV'
key,value
single_size_bytes,
multi_size_bytes,
single_cold_seconds,
single_warm_seconds,
multi_cold_seconds,
multi_warm_seconds
CSV
echo "Lab folder ready: $LAB_DIR"
echo "Write Dockerfile.single, Dockerfile and .dockerignore in $LAB_DIR/inventory-api, fill $LAB_DIR/results.csv, then run check.sh"
if command -v docker >/dev/null 2>&1; then
  echo "docker found: check.sh will build, measure and inspect"
else
  echo "docker NOT found: check.sh will run the static checks only"
fi
