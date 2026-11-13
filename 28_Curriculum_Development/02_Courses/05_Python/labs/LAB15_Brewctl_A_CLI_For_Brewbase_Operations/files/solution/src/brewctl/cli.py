"""brewctl command line (argparse version): orders list, orders cancel, health, logs report.

Exit codes: 0 success, 1 check failed or partial failure, 2 bad input, 3 API unreachable or error.
"""

import argparse
import sys
from pathlib import Path

from brewctl import __version__
from brewctl.core import DEFAULTS, EXIT_USAGE, UsageError, cmd_cancel, cmd_health, cmd_list, cmd_report, err, resolve


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="brewctl",
        description="Brewbase operations tool.",
        epilog="Settings precedence: flags, then BREWCTL_API/BREWCTL_OUTPUT/BREWCTL_TIMEOUT, then the config file, then defaults. "
        "The API token is read from BREWCTL_TOKEN only.",
    )
    p.add_argument("--version", action="version", version=f"brewctl {__version__}")
    p.add_argument("--api", help=f"orders-api base URL (default {DEFAULTS['api']})")
    p.add_argument("--output", choices=["table", "json"], help="result format (default table)")
    p.add_argument("--timeout", type=float, help="per-request timeout in seconds (default 5)")
    p.add_argument("--config", type=Path, help="TOML config file (default ~/.config/brewctl/config.toml)")
    p.add_argument("--quiet", "-q", action="store_true", help="print nothing on success; use the exit code")
    sub = p.add_subparsers(dest="command", required=True, metavar="COMMAND")

    orders = sub.add_parser("orders", help="list or cancel orders")
    osub = orders.add_subparsers(dest="action", required=True, metavar="ACTION")
    ol = osub.add_parser("list", help="list orders (all pages)")
    ol.add_argument("--status", help="only orders with this status, e.g. PENDING")
    oc = osub.add_parser("cancel", help="cancel orders by ID (use - to read IDs from stdin)")
    oc.add_argument("ids", nargs="+", metavar="ID")
    oc.add_argument("--dry-run", action="store_true", help="show what would be cancelled; change nothing")
    oc.add_argument("--yes", "-y", action="store_true", help="do not ask for confirmation")

    sub.add_parser("health", help="check /healthz and /readyz of the API")

    logs = sub.add_parser("logs", help="log reports")
    lsub = logs.add_subparsers(dest="action", required=True, metavar="ACTION")
    lr = lsub.add_parser("report", help="summarise an NGINX access log")
    lr.add_argument("file", type=Path)
    lr.add_argument("--warn", type=float, default=1.0, help="WARN at this 5xx rate in percent (default 1.0)")
    lr.add_argument("--crit", type=float, default=5.0, help="CRIT (exit 1) at this 5xx rate in percent (default 5.0)")
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    flags = {k: getattr(args, k) for k in ("api", "output", "timeout", "config", "quiet")}
    try:
        cfg = resolve(flags)
        if args.command == "orders" and args.action == "list":
            return cmd_list(cfg, args.status)
        if args.command == "orders":
            return cmd_cancel(cfg, args.ids, args.dry_run, args.yes)
        if args.command == "health":
            return cmd_health(cfg)
        return cmd_report(cfg, args.file, args.warn, args.crit)
    except UsageError as exc:
        err(str(exc))
        return EXIT_USAGE


if __name__ == "__main__":
    sys.exit(main())
