#!/usr/bin/env bash
# C12-LAB07 setup: copy the stand-in orders-api into a working folder and add a dummy .env.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab07}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LAB_DIR"
rm -rf "$LAB_DIR/orders-api"
cp -r "$HERE/files/orders-api" "$LAB_DIR/orders-api"
# A fake secret file so that .dockerignore has something to keep out. It is not a real credential.
printf 'DB_PASSWORD=not-a-real-password-lab-only\n' > "$LAB_DIR/orders-api/.env"
mkdir -p "$LAB_DIR/orders-api/node_modules/.cache"
echo "local cache" > "$LAB_DIR/orders-api/node_modules/.cache/x"
echo "Lab folder ready: $LAB_DIR/orders-api"
echo "Write $LAB_DIR/orders-api/Dockerfile and $LAB_DIR/orders-api/.dockerignore, then run check.sh"
if command -v docker >/dev/null 2>&1; then
  echo "docker found: check.sh will run the build and run-time checks"
else
  echo "docker NOT found: check.sh will run the static checks only"
fi
