#!/usr/bin/env bash
# C06-LAB15 cleanup: stop the API stub and remove ~/c06-lab15.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$here/files/serve-api.sh" stop 8065
rm -rf "$HOME/c06-lab15"
echo "removed $HOME/c06-lab15"
