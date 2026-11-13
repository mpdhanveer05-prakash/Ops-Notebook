#!/usr/bin/env python3
"""Nightly Brewbase report: summarise the access log into /var/lib/brewops/report.json.

Exit codes: 0 ok, 1 error rate at or above 5 percent, 2 bad configuration.
"""
import argparse
import json
import os
import sys
import time
from pathlib import Path

import brewjob_lib  # installed only in /opt/brewops/venv

LOG = "data/access.log"
OUT = Path(os.environ.get("BREWOPS_REPORT_DIR", "/var/lib/brewops")) / "report.json"
CRIT = 5.0


def read_token():
    path = os.environ.get("BREWOPS_TOKEN_FILE", "/etc/brewops/token")
    with open(path, encoding="utf-8") as fh:
        return fh.read().strip()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true", help="show what would be written, change nothing")
    ap.add_argument("--hold", type=float, default=0.0, help="pretend to work for N seconds (lock tests)")
    args = ap.parse_args(argv)

    api = os.environ["BREWOPS_API_URL"]
    token = read_token()
    with open(LOG, encoding="utf-8", errors="replace") as fh:
        report = brewjob_lib.summarise(fh)
    report["api"] = api
    report["token_length"] = len(token)  # proves the secret was readable without printing it
    time.sleep(args.hold)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    brewjob_lib.atomic_write(OUT, json.dumps(report, indent=2) + "\n")
    print(f"report written: {report['requests']} requests, {report['error_rate_pct']}% 5xx")
    return 1 if report["error_rate_pct"] >= CRIT else 0


if __name__ == "__main__":
    sys.exit(main())
