#!/usr/bin/env bash
# C05-LAB17 setup: create the colleague's brewctl repository (broken: see README) and a tools venv with uv.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB17_DIR:-$HOME/c05-lab17}
PYTHON=${PYTHON:-python3}
mkdir -p "$base"
if [[ ! -d $base/tools ]]; then
  "$PYTHON" -m venv "$base/tools"
fi
if [[ -x $base/tools/bin/python ]]; then tpy=$base/tools/bin/python; else tpy=$base/tools/Scripts/python.exe; fi
"$tpy" -m pip install --quiet --disable-pip-version-check uv==0.13.8
if [[ ! -d $base/brewctl/.git ]]; then
  cp -r "$here/files/brewctl" "$base/brewctl"
  chmod +x "$base/brewctl/bootstrap.sh" "$base/brewctl/scripts/nightly-report"
  git -C "$base/brewctl" init --quiet --initial-branch=main
  git -C "$base/brewctl" add -A
  git -C "$base/brewctl" -c user.name=colleague -c user.email=colleague@example.com commit --quiet -m "brewctl 0.5.0"
fi
echo "repository: $base/brewctl"
echo "uv for this lab: export PATH=\"$(dirname "$tpy"):\$PATH\""
