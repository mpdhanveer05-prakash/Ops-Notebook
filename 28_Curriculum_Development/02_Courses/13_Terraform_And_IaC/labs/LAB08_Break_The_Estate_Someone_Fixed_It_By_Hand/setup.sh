#!/usr/bin/env bash
# C13-LAB08 setup: builds the estate with version 1 of the code, then injects the faults.
#  1. the container's restart policy is changed by hand (drift)
#  2. a cache volume is created by hand (unmanaged)
#  3. the code is "tidied": a resource is renamed without a moved block
#  4. the legacy network block is deleted from the code, but the network is still in state
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab08}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
command -v jq >/dev/null || { echo "ERROR: jq is required (sudo apt install -y jq)" >&2; exit 1; }
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/env" "$LAB_DIR/ids"
cd "$LAB_DIR/env"
cp "$HERE/files/main_v1.tf" main.tf
cp "$HERE/files/drift_check.sh" "$LAB_DIR/drift_check.sh"
chmod +x "$LAB_DIR/drift_check.sh"
"$TF" init -input=false -no-color >/dev/null
"$TF" apply -auto-approve -input=false -no-color >/dev/null

# remember what must survive the clean-up
docker inspect -f '{{.Id}}' c13-lab08-web > "$LAB_DIR/ids/web.id"
docker network inspect -f '{{.Id}}' c13-lab08-legacy > "$LAB_DIR/ids/legacy.id"

# the faults
docker update --restart=always c13-lab08-web >/dev/null
docker volume create c13-lab08-cache >/dev/null
cp "$HERE/files/main_broken.tf" main.tf

echo "Estate built and broken in $LAB_DIR/env (tool: $TF)."
echo "Start with: cd $LAB_DIR/env && $TF plan"
echo "Rules: no resource may be destroyed; the web container and the legacy network must keep their IDs. Write decisions.md."
