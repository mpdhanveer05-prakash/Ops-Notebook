#!/usr/bin/env bash
# C06-LAB22 setup (broken start): create the brewbase-ops toolkit repository in ~/c06-lab22/brewbase-ops
# (or $C06_LAB22_DIR/brewbase-ops) exactly as it "works on the author's laptop", and install the tools a
# clean-machine test needs on this machine (make, git, curl, jq, mawk) if they are missing.
#   bash setup.sh        (uses sudo only for apt-get)
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C06_LAB22_DIR:-$HOME/c06-lab22}
repo=$base/brewbase-ops

need=()
for c in make git curl jq; do
  command -v "$c" >/dev/null 2>&1 || need+=("$c")
done
if [[ -r /etc/debian_version ]] && ! command -v mawk >/dev/null 2>&1; then need+=(mawk); fi
if ((${#need[@]})); then
  sudo env DEBIAN_FRONTEND=noninteractive apt-get update -qq
  sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${need[@]}" >/dev/null
fi

if [[ -e $repo ]]; then
  echo "setup: $repo already exists; run cleanup.sh first for a fresh start" >&2
  exit 1
fi
mkdir -p "$base"
cp -R "$here/files/brewbase-ops" "$repo"
chmod +x "$repo"/bin/*
git -C "$repo" init -q
git -C "$repo" config user.name "C06 learner"
git -C "$repo" config user.email "learner@example.com"
git -C "$repo" add -A
git -C "$repo" commit -q -m "brewbase-ops 0.9.0 as it works on the author's laptop"
git -C "$repo" tag v0.9.0

echo "setup: ready (broken start) in $repo"
echo "  try it the way a new colleague would:  bash $here/files/cleanroom.sh $repo"
