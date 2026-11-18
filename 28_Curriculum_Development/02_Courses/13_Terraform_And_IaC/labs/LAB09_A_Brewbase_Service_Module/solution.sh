#!/usr/bin/env bash
# C13-LAB09 reference solution: release v1.0.0, consume it from Git, release v1.1.0, upgrade with no changes planned.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab09}"
. "$HERE/files/lib.sh"
find_tools
GIT=(git -C "$LAB_DIR/module-repo" -c user.name=lab -c user.email=lab@example.invalid)

echo "== release v1.0.0"
cp "$HERE"/files/module-v1.0.0/* "$LAB_DIR/module-repo/"
"${GIT[@]}" add -A
"${GIT[@]}" commit -q -m "brewbase-service v1.0.0"
"${GIT[@]}" tag v1.0.0

echo "== consume v1.0.0 and apply"
cd "$LAB_DIR/root"
"$TF" init -input=false -no-color >/dev/null
"$TF" apply -auto-approve -input=false -no-color >/dev/null
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

echo "== release v1.1.0 (new optional input, default keeps behaviour)"
cp "$HERE"/files/module-v1.1.0/* "$LAB_DIR/module-repo/"
"${GIT[@]}" add -A
"${GIT[@]}" commit -q -m "brewbase-service v1.1.0: optional memory_mb"
"${GIT[@]}" tag v1.1.0

echo "== upgrade the root to v1.1.0: expect no changes"
sed -i 's#?ref=v1.0.0#?ref=v1.1.0#' main.tf
"$TF" init -upgrade -input=false -no-color >/dev/null
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null
echo "Done. Now run: bash check.sh"
