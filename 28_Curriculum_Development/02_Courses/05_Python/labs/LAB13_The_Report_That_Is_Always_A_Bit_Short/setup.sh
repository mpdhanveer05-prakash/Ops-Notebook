#!/usr/bin/env bash
# C05-LAB13 setup: create ~/c05-lab13 with a virtual environment (requests), install the buggy
# inventory_report.py "as found", copy the mock API and the five-seed checker, start the mock on 8130.
# Re-running restores the buggy script (your copy is saved as inventory_report.py.mine if it differs).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab13"
PY="${PYTHON:-python3}"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
mkdir -p "$work"
if [[ -f $work/inventory_report.py ]] && ! cmp -s "$work/inventory_report.py" "$here/files/inventory_report.py"; then
  cp "$work/inventory_report.py" "$work/inventory_report.py.mine"
fi
cp "$here/files/inventory_report.py" "$here/files/mock_inventory_api.py" "$here/files/check_runs.py" \
   "$here/files/requirements.txt" "$work/"
if [[ ! -x $work/.venv/bin/python && ! -x $work/.venv/Scripts/python ]]; then
  if ! "$PY" -m venv "$work/.venv" 2> /dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv
    rm -rf "$work/.venv"; "$PY" -m venv "$work/.venv"
  fi
fi
vpy="$work/.venv/bin/python"; [[ -x $vpy ]] || vpy="$work/.venv/Scripts/python"
"$vpy" -m pip install --quiet --disable-pip-version-check -r "$work/requirements.txt"
pidfile="$work/mock.pid"
if [[ -f $pidfile ]]; then kill "$(cat "$pidfile")" 2> /dev/null || true; rm -f "$pidfile"; fi
nohup "$vpy" "$work/mock_inventory_api.py" --port 8130 --seed 1 > "$work/mock.log" 2>&1 &
echo $! > "$pidfile"
for _ in $(seq 1 50); do
  if "$vpy" -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1:8130/healthz", timeout=1)' 2> /dev/null; then break; fi
  sleep 0.1
done
echo "Mock inventory API on http://127.0.0.1:8130; the dashboard says: $("$vpy" -c 'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8130/_truth").read().decode().strip())')"
echo "The report says:"
BREWBASE_TOKEN=lab-token-123 "$vpy" "$work/inventory_report.py" || true
