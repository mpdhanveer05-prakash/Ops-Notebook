#!/usr/bin/env bash
# C16-LAB05 setup: creates the working folder, a throwaway SSH key pair and the STARTER user-data (with gaps to fill).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab05}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import yaml" >/dev/null 2>&1 || PYTHON=python
"$PYTHON" -c "import yaml" >/dev/null 2>&1 || { echo "PyYAML is needed: pip install pyyaml" >&2; exit 1; }
mkdir -p "$LAB_DIR"
if [ ! -f "$LAB_DIR/id_lab" ]; then
  ssh-keygen -t ed25519 -N "" -C brewops-lab -f "$LAB_DIR/id_lab" -q
fi
PUB="$(cut -d' ' -f1,2 "$LAB_DIR/id_lab.pub")"
sed "s|@PUBKEY@|$PUB|" "$HERE/files/user-data.starter.tmpl" > "$LAB_DIR/user-data.yaml"
cp "$HERE/files/validate_userdata.py" "$HERE/files/mock_imds.py" "$LAB_DIR/"
rm -f "$LAB_DIR/notes.md"
echo "Lab folder ready: $LAB_DIR"
echo "Edit $LAB_DIR/user-data.yaml, then run: bash check.sh"
