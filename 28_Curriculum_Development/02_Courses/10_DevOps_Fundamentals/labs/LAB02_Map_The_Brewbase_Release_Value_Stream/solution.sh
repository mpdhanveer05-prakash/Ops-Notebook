#!/usr/bin/env bash
# C10-LAB02 reference solution: computes results.csv and writes map.md from steps.csv.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c10-lab02}"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
[ -f "$LAB_DIR/steps.csv" ] || bash "$HERE/setup.sh"
{ echo "metric,value"; "$PY" "$HERE/files/expected.py" "$LAB_DIR/steps.csv" | tr -d '\r' | sed 's/=/,/'; } > "$LAB_DIR/results.csv"
"$PY" - "$LAB_DIR" <<'EOT'
import csv, sys, datetime as dt
d = sys.argv[1]
rows = list(csv.DictReader(open(d + "/steps.csv", newline="")))
f = lambda s: dt.datetime.strptime(s, "%Y-%m-%d %H:%M")
out = ["# Value stream map", ""]
prev = None
for r in rows:
    w = 0 if prev is None else (f(r["started"]) - prev).total_seconds() / 3600
    prev = f(r["finished"])
    out.append(f"- Step {r['step']}: {r['name']} ({r['team']}): process {int(r['hands_on_minutes'])/60:g} h, wait before {w:g} h, %C/A {r['pct_complete_accurate']}")
out += ["", "# Constraint and justification", "",
 "The constraint is the Change advisory board approval. 120 hours of waiting sit in front of a step that takes one hour of work, which is the longest queue in the stream (the next longest is manual regression testing at 90 hours). Because the board meets on a fixed rhythm, every change queues for it no matter how fast development was, so it limits the flow of the whole stream. Of the 532 hours of lead time, 486 are waiting, so flow efficiency is only about 8.6 percent: speeding up the work steps alone cannot help much.",
 "", "# Predicted effect of the two changes", "",
 "Change A (approval wait 120 h down to 24 h): lead time falls from 532 to 436 hours and flow efficiency rises to about 10.6 percent.",
 "Change B (regression wait 90 h to 8 h and testing 12 h to 2 h through automation): lead time falls to 440 hours; flow efficiency actually falls to about 8.2 percent because process time shrinks too, which shows why lead time is the better headline measure.",
 "Both together: lead time 344 hours, flow efficiency about 10.5 percent."]
open(d + "/map.md", "w").write("\n".join(out) + "\n")
EOT
echo "Reference solution written to $LAB_DIR"
