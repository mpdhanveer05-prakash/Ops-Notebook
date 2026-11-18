#!/usr/bin/env bash
# C11-LAB16 reference solution: remove the unreachable feed, restore a usable SDK pin, include the tests in the solution,
# and install the finished pipeline (UseDotNet, NuGetAuthenticate, cache, TRX and coverage publishing, version, container image).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab16}"
cd "$LAB_DIR/inventory-api"
rm -f nuget.config
cp "$HERE/files/inventory-api/global.json" "$HERE/files/inventory-api/InventoryApi.slnx" "$HERE/files/inventory-api/azure-pipelines.yml" .
mkdir -p scripts
cp "$HERE/files/inventory-api/scripts/version.sh" scripts/version.sh
git -c user.name=lab -c user.email=lab@example.test add -A
git -c user.name=lab -c user.email=lab@example.test commit -q -m "Fix feed, SDK pin and test discovery; finish the pipeline" || true
echo "solution applied"
