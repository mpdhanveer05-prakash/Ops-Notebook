#!/usr/bin/env bash
# C13-LAB02 cleanup: destroys anything still applied, removes the container, deletes the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab02}"
. "$HERE/files/lib.sh"
find_tools || true
for pair in "terraform:terraform" "tofu:opentofu"; do
  T="${pair%%:*}"; D="$LAB_DIR/${pair##*:}"
  if [ -d "$D" ] && have "$T"; then (cd "$D" && "$T" destroy -auto-approve -input=false >/dev/null 2>&1) || true; fi
done
docker rm -f c13-lab02-web >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
if [ -n "$(docker ps -aq --filter name=c13-lab02-web 2>/dev/null)" ]; then echo "FAIL container left behind"; exit 1; fi
echo "Cleaned up."
