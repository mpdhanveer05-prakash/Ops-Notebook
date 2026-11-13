#!/usr/bin/env bash
# C16-LAB07 check: prints PASS/FAIL lines, exits non-zero on any failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab07}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import yaml" >/dev/null 2>&1 || PYTHON=python
rc=0
if ! "$PYTHON" "$LAB_DIR/validate_userdata.py" "$LAB_DIR/user-data.yaml" "$LAB_DIR/id_lab.pub"; then rc=1; fi
if [ -f "$LAB_DIR/incident-note.md" ]; then
  for h in Symptom Cause Fix Prevention; do
    if grep -qi "^## *$h" "$LAB_DIR/incident-note.md"; then echo "PASS incident note has a '$h' section"; else echo "FAIL incident note lacks a '## $h' section"; rc=1; fi
  done
else
  echo "FAIL incident-note.md not written yet"; rc=1
fi
if [ "${LIVE:-0}" = "1" ]; then
  if curl -fsS --max-time 10 "http://${VM_IP:?set VM_IP}/" | grep -q Brewbase; then echo "PASS live VM serves the Brewbase page"; else echo "FAIL live VM did not return the Brewbase page"; rc=1; fi
fi
exit $rc
