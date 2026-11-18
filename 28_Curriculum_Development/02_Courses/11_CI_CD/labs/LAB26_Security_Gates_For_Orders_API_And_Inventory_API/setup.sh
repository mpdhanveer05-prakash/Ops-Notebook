#!/usr/bin/env bash
# C11-LAB26 setup: copy the planted project, the gating-policy tool and a synthetic scan report to ~/c11-lab26.
set -euo pipefail
PY=python3; "$PY" -c pass >/dev/null 2>&1 || PY=python
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab26}"
rm -rf "$LAB_DIR"; mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/." "$LAB_DIR/"
chmod +x "$LAB_DIR"/*.py
# one time-limited exception for the MEDIUM finding SYNTH-0004, expiring in 30 days
EXP="$("$PY" -c 'import datetime; print(datetime.date.today() + datetime.timedelta(days=30))')"
cat > "$LAB_DIR/exceptions.json" <<JSON
{"exceptions": [
  {"id": "SYNTH-0004", "owner": "team-orders", "reason": "Not reachable: the vulnerable function is never called; upgrade scheduled", "expires": "$EXP"}
]}
JSON
echo "lab ready in $LAB_DIR: planted/ (project with planted issues), sample/trivy-sample.json, policy_gate.py, exceptions.json"
