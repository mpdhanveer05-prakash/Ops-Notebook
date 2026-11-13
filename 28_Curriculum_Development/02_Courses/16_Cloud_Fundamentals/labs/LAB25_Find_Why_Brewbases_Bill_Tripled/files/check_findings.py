#!/usr/bin/env python3
"""Check C16-LAB25 deliverables against the answer key (amounts within tolerance_pct)."""
import json
import re
import sys
from pathlib import Path

work = Path(sys.argv[1])
key = json.loads((work / ".answer_key.json").read_text(encoding="utf-8"))
fails = 0


def ok(msg):
    print("PASS", msg)


def bad(msg):
    global fails
    fails += 1
    print("FAIL", msg)


f = work / "findings.json"
if not f.exists():
    bad("findings.json is missing (the bill is still unexplained)")
    data = {}
else:
    try:
        data = json.loads(f.read_text(encoding="utf-8"))
        ok("findings.json is valid JSON")
    except ValueError as e:
        bad(f"findings.json is not valid JSON: {e}")
        data = {}

got = {c.get("id"): c for c in data.get("causes", []) if isinstance(c, dict)}
tol = key["tolerance_pct"] / 100
for cid, amount in key["causes"].items():
    c = got.get(cid)
    if c is None:
        bad(f"cause {cid} not reported (use the ids listed in the README)")
        continue
    try:
        v = float(c["amount_usd"])
    except (KeyError, TypeError, ValueError):
        bad(f"cause {cid} has no numeric amount_usd")
        continue
    if abs(v - amount) <= tol * amount:
        ok(f"{cid}: {v:.2f} is within {key['tolerance_pct']} percent of the true amount")
    else:
        bad(f"{cid}: {v:.2f} is outside {key['tolerance_pct']} percent of the true amount")
    if not str(c.get("evidence", "")).strip():
        bad(f"{cid}: evidence field is empty")
extra = set(got) - set(key["causes"])
if extra:
    bad(f"unknown cause ids: {sorted(extra)}")

n = work / "incident_note.md"
if not n.exists():
    bad("incident_note.md is missing")
else:
    t = n.read_text(encoding="utf-8")
    low = t.lower()
    words = len(re.findall(r"\w+", t))
    (ok if words >= 120 else bad)(f"incident note has {words} words (need at least 120)")
    for h in ("impact", "cause", "prevention"):
        (ok if h in low else bad)(f"incident note mentions '{h}'")
    controls = [k for k in ("budget", "anomaly", "tag", "endpoint", "retention", "log level", "cleanup") if k in low]
    (ok if len(controls) >= 3 else bad)(f"note names at least 3 preventive controls (found {controls})")
sys.exit(1 if fails else 0)
