#!/usr/bin/env python3
"""Gating policy for Trivy JSON reports: decide which findings block a release.

  policy_gate.py REPORT.json [--exceptions exceptions.json] [--block CRITICAL,HIGH] [--fixed-only] [--today YYYY-MM-DD]
  policy_gate.py --selftest

Policy (the lab's choices, change them on purpose):
  * a finding blocks when its severity is in --block (default CRITICAL,HIGH);
  * with --fixed-only, a finding with no fixed version does not block (nothing to upgrade to) but is still listed;
  * an exception (id + owner + reason + expires) lets a finding pass until its expiry date; an expired exception
    does NOT apply, and an exception with no expiry or no owner is itself an error;
  * exit status: 0 = nothing blocks, 1 = something blocks or an exception is invalid.
Input is the JSON format written by `trivy fs|image --format json` (Results[].Vulnerabilities[]). Standard library only.
"""
import argparse
import datetime
import json
import sys


def load_exceptions(path):
    if not path:
        return {}, []
    data = json.load(open(path, encoding="utf-8"))
    problems, table = [], {}
    for e in data.get("exceptions", []):
        missing = [k for k in ("id", "owner", "reason", "expires") if not e.get(k)]
        if missing:
            problems.append(f"exception {e.get('id', '?')} is missing {', '.join(missing)}")
            continue
        table[e["id"]] = e
    return table, problems


def findings(report):
    for result in report.get("Results", []) or []:
        for v in result.get("Vulnerabilities", []) or []:
            yield result.get("Target", "?"), v


def decide(report, exceptions, block, fixed_only, today):
    blocking, waived, informational = [], [], []
    for target, v in findings(report):
        vid, sev, fixed = v.get("VulnerabilityID"), v.get("Severity", "UNKNOWN"), v.get("FixedVersion", "")
        line = f"{sev:8} {vid} {v.get('PkgName')} {v.get('InstalledVersion')} (fixed: {fixed or 'none'}) in {target}"
        if sev not in block:
            informational.append(line)
            continue
        exc = exceptions.get(vid)
        if exc and datetime.date.fromisoformat(exc["expires"]) >= today:
            waived.append(line + f"  [exception until {exc['expires']}, owner {exc['owner']}]")
        elif fixed_only and not fixed:
            informational.append(line + "  [no fix available: not blocking]")
        else:
            blocking.append(line + ("  [exception EXPIRED " + exc["expires"] + "]" if exc else ""))
    return blocking, waived, informational


def selftest():
    report = {"Results": [{"Target": "app", "Vulnerabilities": [
        {"VulnerabilityID": "SYNTH-0001", "PkgName": "libfoo", "InstalledVersion": "1.0", "FixedVersion": "1.1", "Severity": "CRITICAL"},
        {"VulnerabilityID": "SYNTH-0002", "PkgName": "libbar", "InstalledVersion": "2.0", "FixedVersion": "", "Severity": "HIGH"},
        {"VulnerabilityID": "SYNTH-0003", "PkgName": "libbaz", "InstalledVersion": "3.0", "FixedVersion": "3.1", "Severity": "MEDIUM"},
        {"VulnerabilityID": "SYNTH-0004", "PkgName": "libqux", "InstalledVersion": "4.0", "FixedVersion": "4.2", "Severity": "HIGH"}]}]}
    today = datetime.date(2026, 11, 17)
    ok = lambda cond, msg: print(("PASS " if cond else "FAIL ") + msg) or cond
    res = []
    b, w, i = decide(report, {}, {"CRITICAL", "HIGH"}, False, today)
    res.append(ok(len(b) == 3 and len(i) == 1, "no exceptions, block CRITICAL and HIGH: three block, the MEDIUM is informational"))
    b, w, i = decide(report, {}, {"CRITICAL", "HIGH"}, True, today)
    res.append(ok(len(b) == 2 and len(i) == 2, "fixed-only: the HIGH with no fixed version stops blocking"))
    live = {"SYNTH-0004": {"id": "SYNTH-0004", "owner": "team-orders", "reason": "r", "expires": "2026-12-01"}}
    b, w, i = decide(report, live, {"CRITICAL", "HIGH"}, True, today)
    res.append(ok(len(b) == 1 and len(w) == 1, "a live exception waives one finding"))
    old = {"SYNTH-0004": {"id": "SYNTH-0004", "owner": "team-orders", "reason": "r", "expires": "2026-11-01"}}
    b, w, i = decide(report, old, {"CRITICAL", "HIGH"}, True, today)
    res.append(ok(len(b) == 2 and not w and any("EXPIRED" in x for x in b), "an expired exception no longer waives, and the line says so"))
    return 0 if all(res) else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("report", nargs="?")
    ap.add_argument("--exceptions")
    ap.add_argument("--block", default="CRITICAL,HIGH")
    ap.add_argument("--fixed-only", action="store_true")
    ap.add_argument("--today", default=None)
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if not a.report:
        ap.error("a report is required")
    today = datetime.date.fromisoformat(a.today) if a.today else datetime.date.today()
    exceptions, problems = load_exceptions(a.exceptions)
    blocking, waived, info = decide(json.load(open(a.report, encoding="utf-8")), exceptions, set(a.block.split(",")), a.fixed_only, today)
    for p in problems:
        print("ERROR", p)
    for tag, lines in (("BLOCK", blocking), ("WAIVED", waived), ("INFO", info)):
        for line in lines:
            print(f"{tag:6} {line}")
    print(f"summary: {len(blocking)} blocking, {len(waived)} waived, {len(info)} informational")
    return 1 if blocking or problems else 0


if __name__ == "__main__":
    sys.exit(main())
