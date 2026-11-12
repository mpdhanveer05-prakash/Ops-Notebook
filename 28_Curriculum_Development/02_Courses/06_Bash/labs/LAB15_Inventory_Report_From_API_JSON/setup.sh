#!/usr/bin/env bash
# C06-LAB15 setup: make sure jq and curl are installed, copy the API data and saved CLI samples into
# ~/c06-lab15, and start the local API stub on http://127.0.0.1:8065.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo only to install jq
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab15"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
if ! command -v jq >/dev/null || ! command -v curl >/dev/null; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq jq curl
  else
    as_root dnf install -y -q jq curl
  fi
fi
jq --version
mkdir -p "$work/api" "$work/samples"
cp "$here"/files/api/*.json "$work/api/"
cp "$here"/files/samples/*.json "$work/samples/"
cp "$here/files/serve-api.sh" "$work/serve-api.sh"
[[ -f $work/inventory-report.sh ]] || printf '%s\n' '#!/usr/bin/env bash' '# inventory-report.sh - Brewbase reports from API JSON with jq (C06-LAB15)' '' > "$work/inventory-report.sh"
bash "$work/serve-api.sh" start "$work/api"
curl -fsS http://127.0.0.1:8065/inventory.json | jq '.items | length'
