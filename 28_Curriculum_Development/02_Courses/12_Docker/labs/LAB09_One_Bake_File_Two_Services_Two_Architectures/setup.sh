#!/usr/bin/env bash
# C12-LAB09 setup: lay out two service folders (reusing the stand-ins from LAB07 and LAB08),
# their Dockerfiles, a lint folder with seeded warnings, and a results template.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab09}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC7="$(ls -d "$HERE"/../LAB07_*/files/orders-api 2>/dev/null | head -1 || true)"
SRC8="$(ls -d "$HERE"/../LAB08_*/files/inventory-api 2>/dev/null | head -1 || true)"
[ -n "$SRC7" ] && [ -n "$SRC8" ] || { echo "LAB07 and LAB08 folders must sit next to this lab (their files/ folders hold the stand-in apps)"; exit 1; }
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/orders-api" "$LAB_DIR/inventory-api" "$LAB_DIR/lint"
cp "$SRC7"/server.js "$SRC7"/package.json "$SRC7"/package-lock.json "$LAB_DIR/orders-api/"
cp "$SRC8"/Program.cs "$SRC8"/InventoryApi.csproj "$LAB_DIR/inventory-api/"
cp "$HERE/files/orders.Dockerfile" "$LAB_DIR/orders-api/Dockerfile"
cp "$HERE/files/inventory.Dockerfile" "$LAB_DIR/inventory-api/Dockerfile"
cp "$HERE/files/inventory-emulated.Dockerfile" "$LAB_DIR/inventory-api/Dockerfile.emulated"
printf 'node_modules\n.git\n.env\n' > "$LAB_DIR/orders-api/.dockerignore"
printf 'bin\nobj\n.git\n' > "$LAB_DIR/inventory-api/.dockerignore"
cp "$HERE/files/lint.Dockerfile" "$LAB_DIR/lint/Dockerfile"
cp "$LAB_DIR/orders-api/package.json" "$LAB_DIR/lint/package.json"
cp "$LAB_DIR/orders-api/server.js" "$LAB_DIR/lint/server.js"
cat > "$LAB_DIR/results.csv" <<'CSV'
key,value
emulated_arm64_seconds,
cross_arm64_seconds,
CSV
echo "Lab folder ready: $LAB_DIR"
echo "Write $LAB_DIR/docker-bake.hcl, fix $LAB_DIR/lint/Dockerfile, fill $LAB_DIR/results.csv, then run check.sh"
if command -v docker >/dev/null 2>&1; then echo "docker found"; else echo "docker NOT found: check.sh will run the static checks only"; fi
