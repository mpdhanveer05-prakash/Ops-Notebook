#!/usr/bin/env bash
# C05-LAB18 setup: brewctl 0.5.0 as a Git repository in the flat, uninstallable layout, plus build and pipx tools.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB18_DIR:-$HOME/c05-lab18}
PYTHON=${PYTHON:-python3}
mkdir -p "$base"
[[ -d $base/tools ]] || "$PYTHON" -m venv "$base/tools"
if [[ -x $base/tools/bin/python ]]; then tpy=$base/tools/bin/python; else tpy=$base/tools/Scripts/python.exe; fi
"$tpy" -m pip install --quiet --disable-pip-version-check build==1.6.1 pipx==1.18.16
if [[ ! -d $base/brewctl/.git ]]; then
  cp -r "$here/files/start" "$base/brewctl"
  git -C "$base/brewctl" init --quiet --initial-branch=main
  git -C "$base/brewctl" add -A
  git -C "$base/brewctl" -c user.name=learner -c user.email=learner@example.com commit --quiet -m "brewctl 0.5.0 (flat layout)"
fi
echo "repository: $base/brewctl"
echo "tools: export PATH=\"$(dirname "$tpy"):\$PATH\"   (python -m build, pipx)"
