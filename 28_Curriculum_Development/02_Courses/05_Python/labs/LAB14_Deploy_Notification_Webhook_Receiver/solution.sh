#!/usr/bin/env bash
# C05-LAB14 reference solution: install the finished receiver.py in ~/c05-lab14.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp "$here/files/solution/receiver.py" "$HOME/c05-lab14/receiver.py"
echo "installed $HOME/c05-lab14/receiver.py"
