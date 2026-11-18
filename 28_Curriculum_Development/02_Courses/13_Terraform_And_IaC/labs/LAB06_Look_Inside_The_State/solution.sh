#!/usr/bin/env bash
# C13-LAB06 reference solution: inspect state, rename with state mv, forget and re-import a volume, preview -replace,
# then (OpenTofu only) migrate a second stack's state to client-side encryption.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab06}"
. "$HERE/files/lib.sh"
find_tools
cd "$LAB_DIR/stack"

"$TF" init -input=false -no-color >/dev/null
"$TF" apply -auto-approve -input=false -no-color >/dev/null

echo "== 1. Look inside the state with jq"
jq '{version, terraform_version, serial, lineage, resources: [.resources[] | {type, name}]}' terraform.tfstate
jq -r '.resources[] | select(.type=="docker_container") | .instances[0].attributes.env[]' terraform.tfstate | tee "$LAB_DIR/password_found.txt"

echo "== 2. Rename the container resource: change the code, then move the state entry"
sed -i 's/resource "docker_container" "db"/resource "docker_container" "database"/' main.tf
"$TF" plan -input=false -no-color | grep -E 'Plan:' || true      # without state mv: 1 to add, 1 to destroy
"$TF" state mv docker_container.db docker_container.database
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

echo "== 3. Forget and re-import the volume"
"$TF" state rm docker_volume.data
"$TF" import -input=false -no-color docker_volume.data c13-lab06-data
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

echo "== 4. Preview a forced replacement"
"$TF" plan -replace=docker_volume.data -input=false -no-color | grep -E 'Plan:' || true

echo "== 5. Client-side state encryption (OpenTofu only)"
if have tofu; then
  cd "$LAB_DIR/enc"
  tofu init -input=false -no-color >/dev/null
  tofu apply -auto-approve -input=false -no-color >/dev/null
  grep -c 'top-secret-lab-value' terraform.tfstate | sed 's/^/clear-text copies of the secret in state before encryption: /'
  cp "$HERE/files/enc/encryption.tofu" encryption.tofu
  tofu apply -auto-approve -input=false -no-color -replace=local_sensitive_file.secret >/dev/null
  cp "$HERE/files/enc/encryption_final.tofu" encryption.tofu
  tofu plan -detailed-exitcode -input=false -no-color >/dev/null
  grep -c 'encrypted_data' terraform.tfstate | sed 's/^/encrypted_data markers in state after encryption: /'
else
  echo "tofu not installed: skipping the encryption part"
fi
echo "Done. Now run: bash check.sh"
