#!/usr/bin/env python3
"""Measure the collaboration of an incident from timeline.csv and tickets.csv (standard library only)."""
import csv
import sys
from datetime import datetime
from pathlib import Path


def ts(s):
    return datetime.fromisoformat(s)


def minutes(a, b):
    return int((ts(b) - ts(a)).total_seconds() // 60)


def main(folder):
    folder = Path(folder)
    rows = list(csv.DictReader(open(folder / "timeline.csv", encoding="utf-8", newline="")))
    tickets = list(csv.DictReader(open(folder / "tickets.csv", encoding="utf-8", newline="")))
    begin = next(r for r in rows if "customer impact begins" in r["event"])
    end = next(r for r in rows if "customer impact ends" in r["event"])
    outage = minutes(begin["time"], end["time"])
    print(f"outage: {begin['time']} to {end['time']} = {outage} minutes ({outage // 60} h {outage % 60} min)")

    alert = next(r for r in rows if r["kind"] == "alert")
    print(f"first alert: {alert['id']} after {minutes(begin['time'], alert['time'])} min, seen by nobody (routed to an Ops mailbox)")

    # first moment a team that owns the faulty change (Ordering) engaged with the incident
    owner = next(r for r in rows if r["team"] == "Ordering" and r["time"] > begin["time"])
    print(f"first Ordering engagement: {owner['id']} after {minutes(begin['time'], owner['time'])} min")

    # first moment the team able to inspect the database acted
    dba = next(r for r in rows if r["team"] == "DBA" and r["kind"] == "action")
    print(f"first DBA action: {dba['id']} after {minutes(begin['time'], dba['time'])} min")

    during = [r for r in rows if begin["time"] <= r["time"] <= end["time"]]
    teams = []
    for r in during:
        if r["team"] not in teams:
            teams.append(r["team"])
    handoffs = [r for r in during if r["kind"] == "handoff"]
    print(f"teams involved during the outage: {len(teams)} ({', '.join(teams)})")
    print(f"hand-offs during the outage: {len(handoffs)} ({', '.join(r['id'] for r in handoffs)})")

    print("ticket waits (opened to accepted):")
    total_wait = 0
    for t in tickets:
        w = minutes(t["opened"], t["accepted"])
        total_wait += w
        print(f"  {t['ticket']:9} {t['from_team']:>8} -> {t['to_team']:<4} waited {w} min")
    incident_wait = sum(minutes(t["opened"], t["accepted"]) for t in tickets if t["ticket"].startswith("INC"))
    print(f"waiting in incident tickets: {incident_wait} min of {outage} min ({100 * incident_wait / outage:.0f}%)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
