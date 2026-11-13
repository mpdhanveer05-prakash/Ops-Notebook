"""brewops command line.

Commands: health, logs FILE, stuck, run [--log FILE].
Exit codes: 0 all checks passed, 1 at least one check failed, 2 bad usage or configuration.
"""

import argparse
import json
import sys
from datetime import UTC, datetime
from pathlib import Path

from brewops import __version__
from brewops.checks import Result, check_services
from brewops.config import Config, ConfigError, load_config
from brewops.logs import log_result, summarise
from brewops.notifier import Deduper, notify
from brewops.stuck import ApiError, fetch_pending, stuck_result


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="brewops", description="Brewbase operations toolkit")
    p.add_argument("--version", action="version", version=f"brewops {__version__}")
    p.add_argument("--config", type=Path, default=None, help="TOML file (default: ./brewops.toml if present)")
    p.add_argument("--output", choices=["text", "json"], default="text")
    sub = p.add_subparsers(dest="command", required=True)
    sub.add_parser("health", help="probe every configured service")
    lg = sub.add_parser("logs", help="5xx rate from an NGINX access log")
    lg.add_argument("file", type=Path)
    sub.add_parser("stuck", help="PENDING orders older than stuck_minutes")
    rn = sub.add_parser("run", help="all checks, then alert on new failures")
    rn.add_argument("--log", type=Path, default=None, help="also check this access log")
    return p


def emit(results: list[Result], output: str) -> None:
    if output == "json":
        print(json.dumps([{"name": r.name, "ok": r.ok, "detail": r.detail} for r in results], indent=2))
        return
    for r in results:
        print(f"{'OK  ' if r.ok else 'FAIL'} {r.name}: {r.detail}")


def stuck_check(cfg: Config, now: datetime) -> Result:
    if not cfg.token:
        raise ConfigError("BREWOPS_TOKEN is not set")
    try:
        orders = fetch_pending(cfg.api_url, cfg.token, cfg.timeout_seconds)
    except ApiError as exc:
        return Result("stuck-orders", False, str(exc))
    return stuck_result(orders, now, cfg.stuck_minutes)


def log_check(path: Path, cfg: Config) -> Result:
    if not path.is_file():
        raise ConfigError(f"no such log file: {path}")
    with path.open(encoding="utf-8", errors="replace") as fh:
        return log_result(summarise(fh), cfg.max_error_rate)


def main(argv: list[str] | None = None, now: datetime | None = None) -> int:
    args = build_parser().parse_args(argv)
    now = now or datetime.now(UTC)
    try:
        cfg_path = args.config
        if cfg_path is None and Path("brewops.toml").is_file():
            cfg_path = Path("brewops.toml")
        cfg = load_config(cfg_path)
        results: list[Result] = []
        if args.command in ("health", "run"):
            results += check_services(cfg.services, cfg.timeout_seconds)
        if args.command in ("stuck", "run"):
            results.append(stuck_check(cfg, now))
        if args.command == "logs":
            results.append(log_check(args.file, cfg))
        if args.command == "run" and args.log is not None:
            results.append(log_check(args.log, cfg))
    except ConfigError as exc:
        print(f"brewops: {exc}", file=sys.stderr)
        return 2
    emit(results, args.output)
    if args.command == "run":
        for message in notify(results, cfg.webhook_url, Deduper(cfg.state_file, cfg.repeat_minutes), now):
            print(f"alert sent: {message}", file=sys.stderr)
    return 0 if all(r.ok for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
