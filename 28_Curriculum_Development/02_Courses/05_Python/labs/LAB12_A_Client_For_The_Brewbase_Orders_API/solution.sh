#!/usr/bin/env bash
# C05-LAB12 reference solution: install the finished brewbase_client.py.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$here/files/solution/brewbase_client.py" "$HOME/c05-lab12/brewbase_client.py"
echo "installed $HOME/c05-lab12/brewbase_client.py"
