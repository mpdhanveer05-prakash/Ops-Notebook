#!/usr/bin/env bash
# C05-LAB12 setup: create ~/c05-lab12 with a virtual environment (requests, httpx), copy the mock
# orders-api and the acceptance tests, add a starter brewbase_client.py and start the mock on 8070.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab12"
PY="${PYTHON:-python3}"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
mkdir -p "$work"
cp "$here/files/mock_orders_api.py" "$here/files/serve-mock.sh" "$here/files/acceptance.py" "$here/files/requirements.txt" "$work/"
[[ -f $work/brewbase_client.py ]] || cp "$here/files/brewbase_client_starter.py" "$work/brewbase_client.py"
if [[ ! -x $work/.venv/bin/python && ! -x $work/.venv/Scripts/python ]]; then
  if ! "$PY" -m venv "$work/.venv" 2> /dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv
    rm -rf "$work/.venv"; "$PY" -m venv "$work/.venv"
  fi
fi
vpy="$work/.venv/bin/python"; [[ -x $vpy ]] || vpy="$work/.venv/Scripts/python"
"$vpy" -m pip install --quiet --disable-pip-version-check -r "$work/requirements.txt"
bash "$work/serve-mock.sh" start 8070
echo "Ready: export BREWBASE_TOKEN=lab-token-123, then edit $work/brewbase_client.py"
