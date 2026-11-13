#!/usr/bin/env python3
"""Compute lead time and recovery time from the evidence the workflow produced (stdlib only).

Usage: python3 lead_time.py WORK_DIR
WORK_DIR contains brewbase-web/ (a git repository with release tags) and deployments.log with lines
    <UTC ts> DEPLOY <tag> <sha>
    <UTC ts> SMOKE  <tag> OK|FAIL
Definitions (same as the DORA metrics in C10-L09, applied to one change):
  change lead time = deployment time of the first good release after v1.0.0 - earliest commit in that release
  recovery time    = time of the first SMOKE OK after a SMOKE FAIL - time of the DEPLOY that failed
"""
import json
import subprocess
import sys
from datetime import datetime, timezone

FMT = "%Y-%m-%dT%H:%M:%SZ"


def t(s):
    return datetime.strptime(s, FMT).replace(tzinfo=timezone.utc)


def git(repo, *args):
    return subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True, check=True).stdout.strip()


def main(work):
    repo = work + "/brewbase-web"
    deploy, smoke, order = {}, {}, []
    for line in open(work + "/deployments.log", encoding="utf-8"):
        parts = line.split()
        if len(parts) < 4:
            continue
        ts, kind, tag = parts[0], parts[1], parts[2]
        if kind == "DEPLOY":
            deploy[tag] = ts
            order.append(tag)
        elif kind == "SMOKE":
            smoke[tag] = (ts, parts[3])
    result = {}
    first_good = next((tg for tg in order[1:] if smoke.get(tg, ("", ""))[1] == "OK"), None)
    if first_good:
        prev = order[order.index(first_good) - 1]
        stamps = git(repo, "log", prev + ".." + first_good, "--format=%aI").splitlines()
        first_commit = min(datetime.fromisoformat(s).astimezone(timezone.utc) for s in stamps)
        result["good_release"] = first_good
        result["change_lead_time_minutes"] = round((t(deploy[first_good]) - first_commit).total_seconds() / 60)
    failed = next((tg for tg in order if smoke.get(tg, ("", ""))[1] == "FAIL"), None)
    if failed:
        later = [tg for tg in order[order.index(failed) + 1:] if smoke.get(tg, ("", ""))[1] == "OK"]
        result["failed_release"] = failed
        if later:
            result["recovery_release"] = later[0]
            result["recovery_time_minutes"] = round((t(smoke[later[0]][0]) - t(deploy[failed])).total_seconds() / 60)
            result["detection_time_minutes"] = round((t(smoke[failed][0]) - t(deploy[failed])).total_seconds() / 60)
    print(json.dumps(result, indent=2))
    json.dump(result, open(work + "/times.json", "w"), indent=2)


if __name__ == "__main__":
    main(sys.argv[1])
