#!/usr/bin/env bash
# C16-LAB07 setup: creates the working folder with a BROKEN user-data file, a throwaway SSH key pair and sample logs.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab07}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import yaml" >/dev/null 2>&1 || PYTHON=python
mkdir -p "$LAB_DIR/logs"
if [ ! -f "$LAB_DIR/id_lab" ]; then
  ssh-keygen -t ed25519 -N "" -C brewops-lab -f "$LAB_DIR/id_lab" -q
fi
cp "$HERE/files/user-data.broken.tmpl" "$LAB_DIR/user-data.yaml"
cp "$HERE/files/console-excerpt.log" "$LAB_DIR/logs/console-excerpt.log"
cp "$HERE/files/validate_userdata.py" "$LAB_DIR/validate_userdata.py"
rm -f "$LAB_DIR/incident-note.md"
echo "Lab folder ready: $LAB_DIR"
echo "Symptom: the Brewbase page on the new VM does not load. Start with logs/console-excerpt.log."
