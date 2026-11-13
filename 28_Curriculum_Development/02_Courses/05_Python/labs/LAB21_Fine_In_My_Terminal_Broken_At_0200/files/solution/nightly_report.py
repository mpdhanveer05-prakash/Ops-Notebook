#!/usr/bin/env python3
"""Nightly Brewbase report: summarise the access log into /var/lib/brewops/report.json.

Safe to run unattended: single-instance lock, --dry-run, absolute paths, atomic output, clear exit codes.
Exit codes: 0 ok, 1 error rate at or above 5 percent, 2 bad configuration, 75 another run holds the lock.
"""
import argparse
import fcntl
import json
import os
import sys
import time
from pathlib import Path

import brewjob_lib  # installed only in /opt/brewops/venv

HERE = Path(__file__).resolve().parent
LOG = Path(os.environ.get("BREWOPS_LOG", HERE.parent / "data" / "access.log"))
OUT = Path(os.environ.get("BREWOPS_REPORT_DIR", "/var/lib/brewops")) / "report.json"
LOCK = Path(os.environ.get("BREWOPS_LOCK", "/run/brewops/nightly.lock"))
CRIT = 5.0
EX_TEMPFAIL = 75


def die(message, code=2):
    print(f"nightly_report: {message}", file=sys.stderr)
    return code


def read_token():
    path = Path(os.environ.get("BREWOPS_TOKEN_FILE", "/etc/brewops/token"))
    mode = path.stat().st_mode & 0o777
    if mode & 0o077:
        raise PermissionError(f"{path} is mode {mode:o}; group and others must have no access (chmod 600)")
    return path.read_text(encoding="utf-8").strip()


def acquire_lock(path):
    """Return an open, locked file descriptor, or None when another process holds the lock."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(fd)
        return None
    return fd  # the kernel drops the lock when this process exits, even if it crashes


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true", help="show what would be written, change nothing")
    ap.add_argument("--hold", type=float, default=0.0, help="pretend to work for N seconds (lock tests)")
    args = ap.parse_args(argv)

    api = os.environ.get("BREWOPS_API_URL")
    if not api:
        return die("BREWOPS_API_URL is not set (add it to the unit's EnvironmentFile=)")
    try:
        token = read_token()
    except OSError as exc:
        return die(f"cannot read the token file: {exc}")

    lock_fd = acquire_lock(LOCK)
    if lock_fd is None:
        return die(f"another run holds {LOCK}; exiting without doing anything", EX_TEMPFAIL)

    with LOG.open(encoding="utf-8", errors="replace") as fh:
        report = brewjob_lib.summarise(fh)
    report["api"] = api
    report["token_length"] = len(token)
    time.sleep(args.hold)
    text = json.dumps(report, indent=2) + "\n"
    if args.dry_run:
        print(f"dry run: would write {len(text)} bytes to {OUT}")
        print(text, end="")
    else:
        OUT.parent.mkdir(parents=True, exist_ok=True)
        brewjob_lib.atomic_write(OUT, text)
        print(f"report written: {report['requests']} requests, {report['error_rate_pct']}% 5xx")
    return 1 if report["error_rate_pct"] >= CRIT else 0


if __name__ == "__main__":
    sys.exit(main())
