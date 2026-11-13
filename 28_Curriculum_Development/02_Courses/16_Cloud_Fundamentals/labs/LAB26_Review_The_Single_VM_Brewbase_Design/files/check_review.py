#!/usr/bin/env python3
"""Check C16-LAB26 deliverables in WORKDIR/review/ (standard library only).

Expected files:
  review/risks.csv     id,pillar,risk,impact,likelihood,severity,owner,mitigation
  review/adr/ADR-*.md  at least 3, each with the required headings
  review/backlog.csv   rank,risk_id,action,effort
"""
import csv
import re
import sys
from pathlib import Path

PILLARS = ["operational-excellence", "security", "reliability", "performance-efficiency",
           "cost-optimization", "sustainability"]
SEVERITIES = {"high": 3, "medium": 2, "low": 1}
ADR_HEADINGS = ["status", "context", "decision", "consequences", "rejected alternatives"]
RISK_COLS = ["id", "pillar", "risk", "impact", "likelihood", "severity", "owner", "mitigation"]

fails = 0


def ok(m):
    print("PASS", m)


def bad(m):
    global fails
    fails += 1
    print("FAIL", m)


def norm_pillar(p):
    p = p.strip().lower().replace(" ", "-").replace("_", "-").replace("isation", "ization")
    return p


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as fh:
        rd = csv.DictReader(fh)
        rows = list(rd)
        return rows, list(rd.fieldnames or [])


def main(work):
    rev = Path(work) / "review"
    risks_f = rev / "risks.csv"
    risks = {}
    if not risks_f.exists():
        bad("review/risks.csv is missing")
    else:
        rows, header = read_csv(risks_f)
        missing = [c for c in RISK_COLS if c not in header]
        if missing:
            bad(f"risks.csv lacks columns {missing}")
        else:
            ok("risks.csv has the required columns")
            rows = [r for r in rows if (r["id"] or "").strip()]
            (ok if len(rows) >= 12 else bad)(f"{len(rows)} risks recorded (need at least 12)")
            seen = {norm_pillar(r["pillar"]) for r in rows}
            unknown = sorted(seen - set(PILLARS))
            if unknown:
                bad(f"unknown pillar names {unknown}; use {PILLARS}")
            gaps = [p for p in PILLARS if p not in seen]
            (ok if not gaps else bad)("every pillar has at least one risk" if not gaps else f"pillars with no risk: {gaps}")
            sev_bad = [r["id"] for r in rows if r["severity"].strip().lower() not in SEVERITIES]
            (ok if not sev_bad else bad)("all severities are High/Medium/Low" if not sev_bad else f"bad severity on {sev_bad}")
            empty = [r["id"] for r in rows if not r["owner"].strip() or not r["mitigation"].strip()]
            (ok if not empty else bad)("every risk has an owner and a mitigation" if not empty else f"missing owner or mitigation on {empty}")
            ids = [r["id"].strip() for r in rows]
            (ok if len(set(ids)) == len(ids) else bad)("risk ids are unique")
            highs = [r for r in rows if r["severity"].strip().lower() == "high"]
            (ok if len(highs) >= 2 else bad)(f"{len(highs)} High risks (need at least 2; a real single-VM design has several)")
            risks = {r["id"].strip(): r for r in rows}

    adr_dir = rev / "adr"
    adrs = sorted(adr_dir.glob("ADR-*.md")) if adr_dir.exists() else []
    (ok if len(adrs) >= 3 else bad)(f"{len(adrs)} ADR files (need at least 3)")
    for a in adrs:
        t = a.read_text(encoding="utf-8")
        low = t.lower()
        heads = [h.strip().lower() for h in re.findall(r"^#+\s*(.+)$", t, re.M)]
        miss = [h for h in ADR_HEADINGS if not any(h in x for x in heads)]
        (ok if not miss else bad)(f"{a.name} has all headings" if not miss else f"{a.name} lacks headings {miss}")
        alt = re.search(r"rejected alternatives\s*\n(.*?)(?=\n#|\Z)", t, re.S | re.I)
        n_alt = len(re.findall(r"^\s*(?:[-*]|\d+\.)\s+", alt.group(1), re.M)) if alt else 0
        (ok if n_alt >= 2 else bad)(f"{a.name} lists {n_alt} rejected alternatives (need at least 2)")
        n_p = sum(1 for p in ("operational", "security", "reliability", "performance", "cost", "sustainability") if p in low)
        (ok if n_p >= 2 else bad)(f"{a.name} names {n_p} pillars in its trade-off (need at least 2)")
        refs = set(re.findall(r"\bR\d{2,}\b", t))
        good = [r for r in refs if r in risks]
        (ok if good else bad)(f"{a.name} refers to a risk id from risks.csv")

    bl = rev / "backlog.csv"
    if not bl.exists():
        bad("review/backlog.csv is missing")
    elif risks:
        rows, _ = read_csv(bl)
        try:
            ranks = [int(r["rank"]) for r in rows]
        except (KeyError, ValueError):
            bad("backlog.csv needs integer column 'rank' (and risk_id, action, effort)")
            return
        (ok if sorted(ranks) == list(range(1, len(ranks) + 1)) else bad)("backlog ranks are 1..N without gaps or duplicates")
        by_risk = {r["risk_id"].strip(): int(r["rank"]) for r in rows}
        unk = [k for k in by_risk if k not in risks]
        (ok if not unk else bad)("backlog only refers to known risks" if not unk else f"unknown risk ids in backlog: {unk}")
        missing_h = [k for k, r in risks.items() if r["severity"].strip().lower() == "high" and k not in by_risk]
        (ok if not missing_h else bad)("every High risk is on the backlog" if not missing_h else f"High risks missing from backlog: {missing_h}")
        no_action = [r["risk_id"] for r in rows if not (r.get("action") or "").strip() or not (r.get("effort") or "").strip()]
        (ok if not no_action else bad)("backlog items have an action and an effort" if not no_action else f"missing action/effort: {no_action}")
        order = [SEVERITIES.get(risks[k]["severity"].strip().lower(), 0) for k, _ in sorted(by_risk.items(), key=lambda kv: kv[1]) if k in risks]
        (ok if order == sorted(order, reverse=True) else bad)("backlog is ordered by severity (High, then Medium, then Low)")


if __name__ == "__main__":
    main(sys.argv[1])
    sys.exit(1 if fails else 0)
