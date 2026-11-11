#!/usr/bin/env bash
# Start brewbase-mini with the settings in brewbase.env (same folder). Press Ctrl+C to stop it.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
set -a                 # export every variable defined while reading the settings file
source ./brewbase.env
set +a
exec python3 -u brewbase_mini.py
