#!/usr/bin/env bash
# One command from a clean clone: install exactly the locked versions, then run lint and tests.
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v uv >/dev/null 2>&1; then
  echo "bootstrap: uv is required (tested with 0.13.8): python3 -m pip install --user uv==0.13.8 or pipx install uv==0.13.8" >&2
  exit 127
fi
uv sync --locked                       # fails if uv.lock does not match pyproject.toml
uv run --locked ruff check .
uv run --locked ruff format --check .
uv run --locked python -m pytest -q
