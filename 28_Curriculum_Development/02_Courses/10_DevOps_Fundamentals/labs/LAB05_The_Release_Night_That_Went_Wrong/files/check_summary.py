#!/usr/bin/env python3
"""Check incident_summary.md against the evidence in the lab folder. Prints PASS/FAIL lines; exit 1 on any FAIL.
This is a mechanical check (structure, evidence, blameless language). A person still judges whether the causes are right."""
import csv
import re
import sys
from pathlib import Path

folder = Path(sys.argv[1])
summary_path = folder / "incident_summary.md"
fails = 0


def report(ok, msg):
    global fails
    print(("PASS " if ok else "FAIL ") + msg)
    if not ok:
        fails += 1


if not summary_path.exists():
    print("FAIL incident_summary.md not found in " + str(folder))
    sys.exit(1)
text = summary_path.read_text(encoding="utf-8")
low = text.lower()
event_ids = {r["id"] for r in csv.DictReader(open(folder / "timeline.csv", encoding="utf-8", newline=""))}

for h in ("Summary", "Impact", "Timeline", "Contributing causes", "What went well", "Recommendations", "Target structure"):
    report(re.search(r"^#{1,3}\s*" + re.escape(h) + r"\s*$", text, re.I | re.M) is not None, f"section '{h}' present")

cited = set(re.findall(r"\bT\d{2}\b", text))
report(len(cited & event_ids) >= 6, f"cites at least 6 real timeline events (found {len(cited & event_ids)})")
report(not (cited - event_ids), "cites no event ID that does not exist" + (f" (unknown: {sorted(cited - event_ids)})" if cited - event_ids else ""))
report(bool(re.search(r"\b185\b|3 hours? (and )?5 minutes|3 ?h 5 ?min", low)), "states the outage length (185 minutes, 3 hours 5 minutes)")

rec_blocks = re.findall(r"(?:^#{2,4}\s*R\d+\b.*$|^\s*(?:[-*]\s*)?\*{0,2}R\d+\*{0,2}[.:)].*$)(?:\n(?!\s*(?:[-*]\s*)?\*{0,2}R\d+\*{0,2}[.:)]|#{1,4}\s).*)*", text, flags=re.M)
report(len(rec_blocks) >= 3, f"at least 3 numbered recommendations R1, R2, R3 (found {len(rec_blocks)})")
good = [b for b in rec_blocks if re.search(r"owner\s*:", b, re.I) and re.search(r"\bT\d{2}\b", b)]
report(len(rec_blocks) >= 3 and len(good) == len(rec_blocks), "every recommendation names an Owner and cites a timeline event")

report(bool(re.search(r"hand-?offs?", low)), "discusses hand-offs")
report(bool(re.search(r"ownership|owns|owner", low)), "discusses ownership")
report(bool(re.search(r"feedback|alert|visibility|dashboard", low)), "discusses feedback or visibility")

names = ["priya", "marcus", "tomasz", "lena", "jonas", "ines", "amara"]
used = [n for n in names if re.search(r"\b" + n + r"\b", low)]
report(not used, "names no individual (roles and teams only)" + (f" (found: {used})" if used else ""))
blame = re.findall(r"\bblam(?:e|ed|es|ing)\b|fault of|should have known|careless|negligen|incompetent|\bfailed to\b", low)
report(not blame, "uses no blaming language" + (f" (found: {sorted(set(blame))})" if blame else ""))
sys.exit(1 if fails else 0)
