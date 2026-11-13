#!/usr/bin/env bash
# Set up a development environment and run the tests. "It works on my machine."
set -euo pipefail
cd "$(dirname "$0")"
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/pip install -e .
.venv/bin/python -m pytest -q
