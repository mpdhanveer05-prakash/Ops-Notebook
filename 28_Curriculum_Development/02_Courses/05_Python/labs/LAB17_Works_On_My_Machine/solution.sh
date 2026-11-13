#!/usr/bin/env bash
# C05-LAB17 reference solution: remove the shadowing file, run the job with the venv interpreter, lock dependencies
# with uv, add pre-commit hooks, fix lint, make bootstrap.sh the one command, and commit.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB17_DIR:-$HOME/c05-lab17}
repo=$base/brewctl
if [[ -d $base/tools/bin ]]; then export PATH="$base/tools/bin:$PATH"; else export PATH="$base/tools/Scripts:$PATH"; fi
cd "$repo"
git rm --quiet --ignore-unmatch requests.py                      # fault 3: shadows the requests package
cp "$here/files/fixes/nightly-report" scripts/nightly-report     # fault 1: wrong interpreter
cp "$here/files/fixes/bootstrap.sh" bootstrap.sh
cp "$here/files/fixes/.pre-commit-config.yaml" .pre-commit-config.yaml
chmod +x bootstrap.sh scripts/nightly-report
git rm --quiet --ignore-unmatch requirements.txt                 # fault 2: unpinned; replaced by uv.lock
sed -i 's/^dev = .*/dev = ["pytest==9.2.0", "pytest-socket==0.8.1", "responses==0.26.3", "ruff==0.17.4", "pre-commit==4.7.0"]/' pyproject.toml
sed -i 's/zip((1, 2), codes)/zip((1, 2), codes, strict=True)/' tests/test_cli.py
uv lock --quiet
uv sync --quiet --locked
uv run --locked ruff check --fix --quiet .
uv run --locked ruff format --quiet .
sed -i 's#Set up with `./bootstrap.sh`, which creates `.venv` and runs the tests.#Set up with `./bootstrap.sh` (needs uv 0.13.8): installs the locked versions from `uv.lock`, then runs lint and tests.#' README.md
git add -A
git -c user.name=learner -c user.email=learner@example.com commit --quiet -m "Lock dependencies, fix shadowing and interpreter, add pre-commit" || true
echo "committed: $(git log --oneline -1)"
