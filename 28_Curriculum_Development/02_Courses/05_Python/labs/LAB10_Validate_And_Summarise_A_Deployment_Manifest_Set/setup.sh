#!/usr/bin/env bash
# C05-LAB10 setup: copy the Brewbase manifests and JSON Schemas into ~/c05-lab10, create a virtual
# environment with pinned PyYAML and jsonschema, and add a starter summarise.py.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab10"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
mkdir -p "$work"
rm -rf "$work/manifests" "$work/schemas"
cp -r "$here/files/manifests" "$here/files/schemas" "$work/"
cp "$here/files/requirements.txt" "$work/"
[[ -f $work/summarise.py ]] || cp "$here/files/summarise_starter.py" "$work/summarise.py"
if [[ ! -x $work/.venv/bin/python ]]; then
  if ! python3 -m venv "$work/.venv" 2> /dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv
    rm -rf "$work/.venv"; python3 -m venv "$work/.venv"
  fi
fi
"$work/.venv/bin/python" -m pip install --quiet --disable-pip-version-check -r "$work/requirements.txt"
"$work/.venv/bin/python" -c 'import yaml, jsonschema; print("PyYAML", yaml.__version__, "| jsonschema ready")'
echo "Ready: source $work/.venv/bin/activate, then edit $work/summarise.py"
