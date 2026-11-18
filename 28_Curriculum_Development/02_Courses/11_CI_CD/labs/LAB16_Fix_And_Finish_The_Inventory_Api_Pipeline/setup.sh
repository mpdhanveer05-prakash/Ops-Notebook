#!/usr/bin/env bash
# C11-LAB16 setup: copy the inventory-api project to a working folder and inject three faults:
# (1) nuget.config points to a private feed (restore fails), (2) global.json pins a missing SDK, (3) the solution file omits the tests.
# Needs git. The local check also needs the .NET 10 SDK (the pipeline installs it on the agent with UseDotNet).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab16}"
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR"
cp -r "$HERE/files/inventory-api" "$LAB_DIR/inventory-api"
cd "$LAB_DIR/inventory-api"
rm -f azure-pipelines.yml
cp "$HERE/files/broken/nuget.config" "$HERE/files/broken/global.json" "$HERE/files/broken/InventoryApi.slnx" "$HERE/files/broken/azure-pipelines.yml" .
git init -q -b main
git -c user.name=lab -c user.email=lab@example.test add -A
git -c user.name=lab -c user.email=lab@example.test commit -q -m "inventory-api with a broken pipeline"
echo "Working copy: $LAB_DIR/inventory-api"
echo "Run the pipeline steps locally to see the symptoms in order:  dotnet restore --locked-mode ; dotnet --version ; dotnet test"
echo "Then push the folder to your Azure DevOps repository and run azure-pipelines.yml there."
