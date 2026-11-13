#!/usr/bin/env python3
"""svc_health.py - report the health of systemd units (C05-LAB09).

Usage: svc_health.py [--timeout SECONDS] [--json] UNIT [UNIT ...]
Exit codes: 0 all units healthy, 1 at least one unit unhealthy,
            2 usage error, 3 a command failed or timed out.

Build it step by step with the lab README. Every command runs with an
argument list (never shell=True) and a timeout.
"""
import argparse
import json
import subprocess
import sys


def main(argv=None):
    parser = argparse.ArgumentParser(description="Report the health of systemd units.")
    parser.add_argument("units", nargs="+", metavar="UNIT")
    parser.add_argument("--timeout", type=float, default=5.0)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)
    # TODO: for each unit, collect active state, failed runs and ports
    return 0


if __name__ == "__main__":
    sys.exit(main())
