#!/usr/bin/env python3
"""svc_health.py - report the health of systemd units (C05-LAB09 reference solution).

Usage: svc_health.py [--timeout SECONDS] [--json] UNIT [UNIT ...]
Exit codes: 0 all units healthy, 1 at least one unit unhealthy,
            2 usage error, 3 a command failed or timed out.
"""
import argparse
import json
import subprocess
import sys

EXIT_OK, EXIT_UNHEALTHY, EXIT_USAGE, EXIT_TOOL = 0, 1, 2, 3


class ToolError(Exception):
    """A helper command could not give us an answer."""


def run(args, timeout):
    """Run one command (argument list, no shell) and return its stdout."""
    try:
        result = subprocess.run(args, capture_output=True, text=True,
                                timeout=timeout, check=True)
    except FileNotFoundError:
        raise ToolError(f"{args[0]}: command not found") from None
    except subprocess.TimeoutExpired:
        raise ToolError(f"{args[0]}: no answer after {timeout}s, killed") from None
    except subprocess.CalledProcessError as e:
        msg = (e.stderr or "").strip().splitlines()
        raise ToolError(f"{args[0]}: exit {e.returncode}: {msg[0] if msg else ''}") from None
    return result.stdout


def unit_state(unit, timeout):
    out = run(["systemctl", "show", unit, "--no-pager",
               "--property=ActiveState,SubState,MainPID,NRestarts"], timeout)
    props = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
    return {
        "active_state": props.get("ActiveState", "unknown"),
        "sub_state": props.get("SubState", "unknown"),
        "main_pid": int(props.get("MainPID", "0") or 0),
        "n_restarts": int(props.get("NRestarts", "0") or 0),
    }


def failed_runs(unit, timeout, since="-1h"):
    """Count 'Failed with result' messages for the unit in the journal (JSON output)."""
    out = run(["journalctl", "--unit", unit, "--since", since,
               "--output=json", "--no-pager", "--quiet"], timeout)
    count = 0
    for line in out.splitlines():
        if not line.strip():
            continue
        entry = json.loads(line)
        message = entry.get("MESSAGE", "")
        if isinstance(message, str) and "Failed with result" in message:
            count += 1
    return count


def listening_ports(pid, timeout):
    """Return sorted TCP ports that process `pid` listens on, parsed from ss."""
    if pid == 0:
        return []
    out = run(["ss", "--tcp", "--listening", "--numeric", "--processes", "--no-header"], timeout)
    ports = set()
    for line in out.splitlines():
        fields = line.split()
        if len(fields) < 5 or f"pid={pid}," not in line:
            continue
        local = fields[3]                      # e.g. 127.0.0.1:8091 or [::]:22
        ports.add(int(local.rsplit(":", 1)[1]))
    return sorted(ports)


def check_unit(unit, timeout):
    report = {"unit": unit, "healthy": False, "errors": []}
    try:
        report.update(unit_state(unit, timeout))
        report["failed_last_hour"] = failed_runs(unit, timeout)
        report["ports"] = listening_ports(report["main_pid"], timeout)
    except ToolError as e:
        report["errors"].append(str(e))
    report["healthy"] = report.get("active_state") == "active" and not report["errors"]
    return report


def main(argv=None):
    p = argparse.ArgumentParser(description="Report the health of systemd units.")
    p.add_argument("units", nargs="+", metavar="UNIT")
    p.add_argument("--timeout", type=float, default=5.0, help="seconds per command (default 5)")
    p.add_argument("--json", action="store_true", help="print JSON instead of text")
    args = p.parse_args(argv)

    reports = [check_unit(u, args.timeout) for u in args.units]
    if args.json:
        print(json.dumps(reports, indent=2))
    else:
        for r in reports:
            state = f"{r.get('active_state', '?')}/{r.get('sub_state', '?')}"
            ports = ",".join(map(str, r.get("ports", []))) or "-"
            print(f"{'OK  ' if r['healthy'] else 'FAIL'} {r['unit']:<26} {state:<18} "
                  f"restarts={r.get('n_restarts', '?')} failed_1h={r.get('failed_last_hour', '?')} ports={ports}")
            for err in r["errors"]:
                print(f"     error: {err}", file=sys.stderr)

    if any(r["errors"] for r in reports):
        return EXIT_TOOL
    if not all(r["healthy"] for r in reports):
        return EXIT_UNHEALTHY
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
