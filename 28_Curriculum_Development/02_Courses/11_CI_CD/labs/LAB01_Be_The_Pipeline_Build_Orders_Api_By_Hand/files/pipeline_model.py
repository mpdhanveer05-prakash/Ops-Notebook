#!/usr/bin/env python3
"""Tiny pipeline timing model used by C11-L01 and C11-LAB01.

A pipeline is a set of jobs; each job has a duration in seconds, a list of jobs it
needs, and a probability that it fails on a typical broken change. The script
computes, for a design:
  - wall-clock time when everything passes (the critical path),
  - the expected time to the first red result when a change is broken, which is
    what a developer actually waits for.
Standard library only. Run:  python3 pipeline_model.py
"""
from itertools import product

# name: (seconds, needs, probability this job is the one that fails on a broken change)
SERIAL = {
    "checkout": (10, [], 0.00),
    "lint": (20, ["checkout"], 0.30),
    "unit": (45, ["lint"], 0.35),
    "build": (60, ["unit"], 0.05),
    "integration": (120, ["build"], 0.20),
    "package": (30, ["integration"], 0.00),
    "e2e": (150, ["package"], 0.10),
}

# Same jobs; cheap checks run side by side, slow ones start only when the build exists.
PARALLEL = {
    "checkout": (10, [], 0.00),
    "lint": (20, ["checkout"], 0.30),
    "unit": (45, ["checkout"], 0.35),
    "build": (60, ["checkout"], 0.05),
    "integration": (120, ["build"], 0.20),
    "package": (30, ["build"], 0.00),
    "e2e": (150, ["package"], 0.10),
}


def finish_times(design):
    """Earliest finish time of every job when all jobs pass and runners are unlimited."""
    done = {}

    def finish(name):
        if name not in done:
            seconds, needs, _ = design[name]
            start = max((finish(n) for n in needs), default=0)
            done[name] = start + seconds
        return done[name]

    for name in design:
        finish(name)
    return done


def expected_time_to_red(design):
    """Expected seconds until the failing job reports, given who fails with which probability."""
    done = finish_times(design)
    total_p = sum(p for _, _, p in design.values())
    return sum(done[n] * p for n, (_, _, p) in design.items()) / total_p


def report(label, design):
    done = finish_times(design)
    sequential = sum(s for s, _, _ in design.values())
    print(f"{label}")
    print(f"  sum of all job durations   : {sequential:4d} s")
    print(f"  wall clock, all green      : {max(done.values()):4d} s")
    print(f"  expected time to red       : {expected_time_to_red(design):6.1f} s")
    return done


if __name__ == "__main__":
    report("Serial pipeline (each job needs the previous one)", SERIAL)
    report("Parallel pipeline (cheap checks side by side)", PARALLEL)
    # Which order of the three cheap checks gives the earliest first failure when run in series?
    cheap = {"lint": (20, 0.30), "unit": (45, 0.35), "build": (60, 0.05)}
    best = None
    for order in product(cheap, repeat=3):
        if len(set(order)) < 3:
            continue
        t, ttr, total_p = 0, 0.0, sum(p for _, p in cheap.values())
        for name in order:
            t += cheap[name][0]
            ttr += t * cheap[name][1]
        ttr /= total_p
        if best is None or ttr < best[0]:
            best = (ttr, order)
    print(f"Best serial order of lint/unit/build for fastest red: {' -> '.join(best[1])} ({best[0]:.1f} s)")
