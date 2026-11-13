#!/usr/bin/env bash
# C05-LAB11 setup (broken start): copy the Brewbase config generator, its templates and values files
# into ~/c05-lab11, create a virtual environment with pinned PyYAML and Jinja2, and render all three
# environments once so the staging symptoms are visible.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab11"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
mkdir -p "$work"
rm -rf "$work/templates" "$work/values" "$work/out"
cp -r "$here/files/start/." "$work/"
if [[ ! -x $work/.venv/bin/python ]]; then
  if ! python3 -m venv "$work/.venv" 2> /dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv
    rm -rf "$work/.venv"; python3 -m venv "$work/.venv"
  fi
fi
"$work/.venv/bin/python" -m pip install --quiet --disable-pip-version-check -r "$work/requirements.txt"
cd "$work"
for env in dev staging prod; do .venv/bin/python gen.py "$env"; done
.venv/bin/python nginx_check.py out/*/nginx-upstream.conf || true
grep -E '^(COUNTRY|API_VERSION|FEATURE_NORDIC_PRICING)=' out/staging/orders-api.env
echo "Ready: the staging output above is wrong. Work in $work"
