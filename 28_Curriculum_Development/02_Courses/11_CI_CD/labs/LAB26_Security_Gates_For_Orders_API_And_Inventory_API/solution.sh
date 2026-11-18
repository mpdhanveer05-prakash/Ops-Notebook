#!/usr/bin/env bash
# C11-LAB26 reference solution (local part): fix the critical finding, add a second time-limited exception, run the gate.
set -euo pipefail
PY=python3; "$PY" -c pass >/dev/null 2>&1 || PY=python
LAB_DIR="${LAB_DIR:-$HOME/c11-lab26}"
cd "$LAB_DIR"
"$PY" - <<'PY'
import datetime, json
report = json.load(open("sample/trivy-sample.json"))
for result in report["Results"]:                       # "upgrade" example-lib: its finding disappears
    result["Vulnerabilities"] = [v for v in result["Vulnerabilities"] if v["VulnerabilityID"] != "SYNTH-0001"]
json.dump(report, open("trivy-fixed.json", "w"), indent=2)
exc = json.load(open("exceptions.json"))
exp = str(datetime.date.today() + datetime.timedelta(days=30))
exc["exceptions"].append({"id": "SYNTH-0003", "owner": "team-orders", "reason": "Fix needs a major upgrade; tracked in the backlog", "expires": exp})
json.dump(exc, open("exceptions.json", "w"), indent=2)
PY
"$PY" policy_gate.py trivy-fixed.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only | tee gate-result.txt
