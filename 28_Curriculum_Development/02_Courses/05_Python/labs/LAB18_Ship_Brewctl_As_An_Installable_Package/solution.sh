#!/usr/bin/env bash
# C05-LAB18 reference solution: src layout, build backend, entry point, version from metadata, tag v1.0.0, build.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB18_DIR:-$HOME/c05-lab18}
repo=$base/brewctl
if [[ -x $base/tools/bin/python ]]; then tpy=$base/tools/bin/python; else tpy=$base/tools/Scripts/python.exe; fi
cd "$repo"
if [[ -d brewctl ]]; then
  mkdir -p src
  git mv brewctl src/brewctl
fi
cp "$here/files/solution/pyproject.toml" pyproject.toml
cp "$here/files/solution/README.md" README.md
cp "$here/files/solution/src/brewctl/__init__.py" src/brewctl/__init__.py
git add -A
git -c user.name=learner -c user.email=learner@example.com commit --quiet -m "Package brewctl 1.0.0: src layout, hatchling, console script" || true
git -c user.name=learner -c user.email=learner@example.com tag -a v1.0.0 -m "brewctl 1.0.0" 2>/dev/null || true
rm -rf dist
"$tpy" -m build --outdir dist . >/dev/null
ls dist
