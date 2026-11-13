"""brewctl command line: orders list, orders cancel, health, logs report.

Exit codes: 0 success, 1 check failed or partial failure, 2 bad input, 3 API unreachable or error.
"""

import argparse
import json
import os
import sys
from pathlib import Path

from brewctl import __version__
from brewctl.client import ApiError, OrdersClient
from brewctl.logparse import summarise
from brewctl.thresholds import classify


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="brewctl", description="Brewbase operations tool")
    p.add_argument("--version", action="version", version=f"brewctl {__version__}")
    p.add_argument("--api", default=os.environ.get("BREWCTL_API", "http://127.0.0.1:3000"))
    p.add_argument("--output", choices=["text", "json"], default="text")
    sub = p.add_subparsers(dest="command", required=True)

    orders = sub.add_parser("orders", help="list or cancel orders")
    osub = orders.add_subparsers(dest="action", required=True)
    ol = osub.add_parser("list", help="list orders")
    ol.add_argument("--status")
    oc = osub.add_parser("cancel", help="cancel orders by id")
    oc.add_argument("ids", nargs="+", type=int)

    logs = sub.add_parser("logs", help="log reports")
    lsub = logs.add_subparsers(dest="action", required=True)
    lr = lsub.add_parser("report", help="summarise an NGINX access log")
    lr.add_argument("file", type=Path)
    lr.add_argument("--warn", type=float, default=1.0, help="warn at this 5xx rate (percent)")
    lr.add_argument("--crit", type=float, default=5.0, help="fail at this 5xx rate (percent)")
    return p


def emit(data, output: str) -> None:
    if output == "json":
        print(json.dumps(data, indent=2))
    elif isinstance(data, list):
        for row in data:
            print("  ".join(f"{k}={v}" for k, v in row.items()))
    else:
        for k, v in data.items():
            print(f"{k}: {v}")


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.command == "logs":
        if not args.file.is_file():
            print(f"brewctl: no such file: {args.file}", file=sys.stderr)
            return 2
        try:
            with args.file.open(encoding="utf-8", errors="replace") as fh:
                report = summarise(fh)
            report["status"] = classify(report["error_rate_pct"], args.warn, args.crit)
        except ValueError as exc:
            print(f"brewctl: {exc}", file=sys.stderr)
            return 2
        emit(report, args.output)
        return 1 if report["status"] == "CRIT" else 0

    token = os.environ.get("BREWCTL_TOKEN")
    if not token:
        print("brewctl: set BREWCTL_TOKEN", file=sys.stderr)
        return 2
    client = OrdersClient(args.api, token)
    if args.action == "list":
        try:
            emit(client.list_orders(args.status), args.output)
        except ApiError as exc:
            print(f"brewctl: {exc}", file=sys.stderr)
            return 3
        return 0
    results, failed = [], 0
    for oid in args.ids:
        try:
            client.cancel(oid)
            results.append({"id": oid, "result": "cancelled"})
        except ApiError as exc:
            failed += 1
            results.append({"id": oid, "result": f"failed: {exc}"})
    emit(results, args.output)
    if failed == len(args.ids):
        return 3
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
