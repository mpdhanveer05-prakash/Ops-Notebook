#!/usr/bin/env python3
"""Critical-path calculator for a CI job graph (standard library only).

  critical_path.py model/baseline.json [--changed web,worker]
  critical_path.py model/baseline.json model/optimised.json --compare

A model is {"jobs": {"name": {"minutes": 3, "needs": ["other"], "component": "orders"}}}. Wall-clock time of a run
is the longest chain of needs (the critical path), assuming enough runners for all jobs that can run at once.
Work is the sum of all job minutes (what you pay for). Jobs with a "component" run only when that component changed,
unless the component is "all". The numbers in the shipped models are ASSUMPTIONS for teaching, not measurements:
replace them with your own timings from real runs.
"""
import argparse
import json
import sys


def evaluate(model, changed=None):
    jobs = model["jobs"]
    active = {n for n, j in jobs.items()
              if changed is None or j.get("component", "all") in ("all", *changed)}
    finish, via = {}, {}

    def end(name):
        if name in finish:
            return finish[name]
        deps = [d for d in jobs[name].get("needs", []) if d in active]
        start, parent = 0.0, None
        for d in deps:
            e = end(d)
            if e > start:
                start, parent = e, d
        finish[name], via[name] = start + jobs[name]["minutes"], parent
        return finish[name]

    for n in active:
        end(n)
    last = max(finish, key=finish.get)
    path, cur = [], last
    while cur:
        path.append(cur)
        cur = via[cur]
    return {"wall": finish[last], "work": sum(jobs[n]["minutes"] for n in active),
            "path": list(reversed(path)), "jobs": len(active)}


def show(label, r):
    print(f"{label}: wall-clock {r['wall']:.1f} min, total work {r['work']:.1f} job-minutes, {r['jobs']} jobs")
    print("  critical path: " + " -> ".join(r["path"]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("models", nargs="+")
    ap.add_argument("--changed", default=None, help="comma-separated components that changed")
    ap.add_argument("--compare", action="store_true")
    a = ap.parse_args()
    changed = a.changed.split(",") if a.changed else None
    results = [evaluate(json.load(open(p)), changed) for p in a.models]
    for p, r in zip(a.models, results):
        show(p, r)
    if a.compare and len(results) == 2:
        b, o = results
        print(f"wall-clock saving: {100 * (1 - o['wall'] / b['wall']):.0f}%   work saving: {100 * (1 - o['work'] / b['work']):.0f}%")
    return 0


if __name__ == "__main__":
    sys.exit(main())
