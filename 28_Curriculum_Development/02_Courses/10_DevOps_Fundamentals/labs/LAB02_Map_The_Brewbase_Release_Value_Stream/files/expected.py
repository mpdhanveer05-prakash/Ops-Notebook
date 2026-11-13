"""Reference calculator used by check.sh and solution.sh. Usage: python expected.py steps.csv
Prints key=value lines. Timestamps are elapsed (calendar) hours; wait time is the gap between the previous
step finishing and this step starting."""
import csv
import datetime as dt
import sys


def parse(s):
    return dt.datetime.strptime(s, "%Y-%m-%d %H:%M")


def metrics(rows, wait_override=None, process_override=None):
    waits, prev = [], None
    for r in rows:
        start, end = parse(r["started"]), parse(r["finished"])
        waits.append(0.0 if prev is None else (start - prev).total_seconds() / 3600)
        prev = end
    proc = [int(r["hands_on_minutes"]) / 60 for r in rows]
    for i, v in (wait_override or {}).items():
        waits[i] = v
    for i, v in (process_override or {}).items():
        proc[i] = v
    return waits, proc


def summary(waits, proc):
    lead = sum(waits) + sum(proc)
    return lead, sum(proc), sum(waits), 100 * sum(proc) / lead


def main(path):
    rows = list(csv.DictReader(open(path, newline="")))
    waits, proc = metrics(rows)
    lead, p, w, fe = summary(waits, proc)
    rolled = 1.0
    for r in rows:
        rolled *= int(r["pct_complete_accurate"]) / 100
    # constraint = the step with the longest wait in front of it
    worst = max(range(len(rows)), key=lambda i: waits[i])
    a_w, a_p = metrics(rows, {7: 24.0})
    b_w, b_p = metrics(rows, {5: 8.0}, {5: 2.0})
    c_w, c_p = metrics(rows, {7: 24.0, 5: 8.0}, {5: 2.0})
    print(f"lead_time_hours={lead:.1f}")
    print(f"process_time_hours={p:.1f}")
    print(f"wait_time_hours={w:.1f}")
    print(f"flow_efficiency_percent={fe:.2f}")
    print(f"rolled_pca_percent={100 * rolled:.2f}")
    print(f"constraint_step={rows[worst]['step']}")
    print(f"change_a_lead_time_hours={summary(a_w, a_p)[0]:.1f}")
    print(f"change_b_lead_time_hours={summary(b_w, b_p)[0]:.1f}")
    print(f"both_lead_time_hours={summary(c_w, c_p)[0]:.1f}")


if __name__ == "__main__":
    main(sys.argv[1])
