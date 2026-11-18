#!/usr/bin/env python3
"""Compute four DORA-style metrics from the pipeline's own deployment events.

  dora.py state/events.jsonl [--env production]      dora.py --selftest

Events are JSON lines. Production deployments have event "production_deploy" with:
  start_ts, ts (end), commit_ts, result ("success" or "failed"), and for failures failed_ts and restored_ts (epoch seconds).
Metrics (definitions follow the classic DORA four; later DORA publications add a fifth, rework rate, see C10-L09):
  deployment frequency        successful production deployments per day over the observed period
  lead time for changes       median seconds from commit to successful production deployment
  change failure rate         failed deployments / all deployments
  failed deployment recovery  median seconds from failure to restored service (formerly "time to restore")
Standard library only.
"""
import argparse
import json
import statistics
import sys


def load(path, env):
    out = []
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line:
            continue
        e = json.loads(line)
        if e.get("event") == "production_deploy" and e.get("env", "production") == env:
            out.append(e)
    return out


def metrics(events):
    if not events:
        return None
    ok = [e for e in events if e["result"] == "success"]
    bad = [e for e in events if e["result"] == "failed"]
    span_days = max((max(e["ts"] for e in events) - min(e["start_ts"] for e in events)) / 86400, 1.0)
    return {
        "deployments": len(events),
        "deployment_frequency_per_day": len(ok) / span_days,
        "lead_time_median_s": statistics.median(e["ts"] - e["commit_ts"] for e in ok) if ok else None,
        "change_failure_rate": len(bad) / len(events),
        "recovery_median_s": statistics.median(e["restored_ts"] - e["failed_ts"] for e in bad) if bad else None,
    }


def show(m):
    if m is None:
        print("no production deployments found")
        return
    lt, rt = m["lead_time_median_s"], m["recovery_median_s"]
    print(f"deployments:            {m['deployments']}")
    print(f"deployment frequency:   {m['deployment_frequency_per_day']:.2f} per day")
    print(f"lead time for changes:  {'n/a' if lt is None else f'{lt / 60:.1f} min (median)'}")
    print(f"change failure rate:    {100 * m['change_failure_rate']:.0f} %")
    print(f"recovery time:          {'n/a' if rt is None else f'{rt:.0f} s (median)'}")


def selftest():
    day = 86400
    ev = [
        {"event": "production_deploy", "env": "production", "start_ts": 0, "ts": 600, "commit_ts": 0, "result": "success"},
        {"event": "production_deploy", "env": "production", "start_ts": day, "ts": day + 600, "commit_ts": day - 1200, "result": "success"},
        {"event": "production_deploy", "env": "production", "start_ts": 2 * day, "ts": 2 * day + 300, "commit_ts": 2 * day - 300, "result": "failed", "failed_ts": 2 * day + 100, "restored_ts": 2 * day + 160},
        {"event": "production_deploy", "env": "production", "start_ts": 3 * day, "ts": 3 * day + 600, "commit_ts": 3 * day - 600, "result": "success"},
    ]
    m = metrics(ev)
    checks = [
        ("four deployments counted", m["deployments"] == 4),
        ("change failure rate is 1 of 4", abs(m["change_failure_rate"] - 0.25) < 1e-9),
        ("median lead time of the three successes is 1200 s", m["lead_time_median_s"] == 1200),
        ("recovery time is 60 s", m["recovery_median_s"] == 60),
        ("frequency is 3 successes over 3.00 days = 1.00 per day", abs(m["deployment_frequency_per_day"] - 3 / (3 + 600 / 86400)) < 0.02),
    ]
    bad = 0
    for name, ok in checks:
        print(("PASS " if ok else "FAIL ") + name)
        bad += not ok
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("events", nargs="?")
    ap.add_argument("--env", default="production")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    if not a.events:
        ap.error("an events file is required")
    show(metrics(load(a.events, a.env)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
