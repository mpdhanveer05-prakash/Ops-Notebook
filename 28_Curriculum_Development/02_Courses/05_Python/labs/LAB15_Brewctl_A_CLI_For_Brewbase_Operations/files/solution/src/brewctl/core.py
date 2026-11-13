"""Shared logic for brewctl: configuration, output and the commands. The CLI layers stay thin."""

from __future__ import annotations

import json
import os
import sys
import tomllib
from dataclasses import dataclass
from pathlib import Path

from brewctl.client import ApiError, OrdersClient
from brewctl.logparse import summarise
from brewctl.thresholds import classify

EXIT_OK, EXIT_FAIL, EXIT_USAGE, EXIT_API = 0, 1, 2, 3
DEFAULTS = {"api": "http://127.0.0.1:3000", "output": "table", "timeout": 5.0}
ENV_NAMES = {"api": "BREWCTL_API", "output": "BREWCTL_OUTPUT", "timeout": "BREWCTL_TIMEOUT"}
COLOURS = {"OK": "32", "WARN": "33", "CRIT": "31"}


class UsageError(Exception):
    """Bad input from the user: reported on stderr, exit code 2."""


@dataclass(frozen=True)
class Config:
    api: str
    output: str
    timeout: float
    quiet: bool
    token: str | None


def default_config_path(env) -> Path:
    base = env.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    return Path(base) / "brewctl" / "config.toml"


def load_file(path: Path) -> dict:
    if not path.is_file():
        return {}
    try:
        with path.open("rb") as fh:
            return tomllib.load(fh)
    except tomllib.TOMLDecodeError as exc:
        raise UsageError(f"{path}: invalid TOML: {exc}") from exc


def resolve(flags: dict, env=None) -> Config:
    """Flags beat environment variables, which beat the config file, which beats built-in defaults."""
    env = os.environ if env is None else env
    path = flags.get("config") or env.get("BREWCTL_CONFIG")
    file_values = load_file(Path(path) if path else default_config_path(env))

    def pick(key):
        if flags.get(key) is not None:
            return flags[key]
        if env.get(ENV_NAMES[key]):
            return env[ENV_NAMES[key]]
        return file_values.get(key, DEFAULTS[key])

    output = pick("output")
    if output not in ("table", "json"):
        raise UsageError(f"output must be table or json, not {output!r}")
    try:
        timeout = float(pick("timeout"))
    except (TypeError, ValueError):
        raise UsageError("timeout must be a number of seconds") from None
    return Config(str(pick("api")), output, timeout, bool(flags.get("quiet")), env.get("BREWCTL_TOKEN"))


def paint(text: str, status: str, stream=None) -> str:
    """Colour a status word, but only on a terminal and only when NO_COLOR is not set."""
    stream = stream or sys.stdout
    if stream.isatty() and "NO_COLOR" not in os.environ and status in COLOURS:
        return f"\033[{COLOURS[status]}m{text}\033[0m"
    return text


def render_table(rows: list[dict]) -> str:
    if not rows:
        return "(none)"
    cols = list(rows[0])
    width = {c: max(len(c), *(len(str(r.get(c, ""))) for r in rows)) for c in cols}
    lines = ["  ".join(c.upper().ljust(width[c]) for c in cols)]
    lines += ["  ".join(str(r.get(c, "")).ljust(width[c]) for c in cols) for r in rows]
    return "\n".join(line.rstrip() for line in lines)


def emit(data, cfg: Config) -> None:
    """Write results to stdout: JSON for machines, an aligned table for people. --quiet writes nothing."""
    if cfg.quiet:
        return
    if cfg.output == "json":
        print(json.dumps(data, indent=2))
    elif isinstance(data, list):
        print(render_table(data))
    else:
        for key, value in data.items():
            print(f"{key}: {value}")


def err(message: str) -> None:
    print(f"brewctl: {message}", file=sys.stderr)


def need_client(cfg: Config) -> OrdersClient:
    if not cfg.token:
        raise UsageError("set BREWCTL_TOKEN (the token is never accepted as a flag: flags show up in ps)")
    return OrdersClient(cfg.api, cfg.token, timeout=cfg.timeout)


def parse_ids(tokens: list[str], stdin) -> tuple[list[int], bool]:
    """Turn ['101', '102'] or ['-'] (read IDs from stdin) into integers; second value is True if stdin was used."""
    from_stdin = tokens == ["-"]
    words = stdin.read().split() if from_stdin else tokens
    try:
        ids = [int(w) for w in words]
    except ValueError:
        raise UsageError(f"order IDs must be integers, got {words!r}") from None
    if not ids:
        raise UsageError("no order IDs given")
    return ids, from_stdin


def cmd_list(cfg: Config, status: str | None) -> int:
    client = need_client(cfg)
    try:
        orders = client.list_orders(status)
    except ApiError as exc:
        err(str(exc))
        return EXIT_API
    emit(orders, cfg)
    return EXIT_OK


def cmd_cancel(cfg: Config, tokens: list[str], dry_run: bool, yes: bool, stdin=None) -> int:
    stdin = stdin or sys.stdin
    client = need_client(cfg)
    ids, from_stdin = parse_ids(tokens, stdin)
    if dry_run:
        emit([{"id": i, "result": "would cancel"} for i in ids], cfg)
        return EXIT_OK
    if not yes:
        if from_stdin or not stdin.isatty():
            raise UsageError("refusing to cancel without --yes when input is not a terminal (try --dry-run first)")
        try:
            answer = input(f"Cancel {len(ids)} order(s) {ids}? [y/N] ")
        except EOFError:  # Ctrl-D or a closed terminal counts as "no"
            answer = ""
        if answer.strip().lower() != "y":
            err("aborted, nothing cancelled")
            return EXIT_FAIL
    results, failed = [], 0
    for oid in ids:
        try:
            client.cancel(oid)
            results.append({"id": oid, "result": "cancelled"})
        except ApiError as exc:
            failed += 1
            results.append({"id": oid, "result": f"failed: {exc}"})
    emit(results, cfg)
    if failed == len(ids):
        return EXIT_API
    return EXIT_FAIL if failed else EXIT_OK


def cmd_health(cfg: Config) -> int:
    client = need_client(cfg)
    rows, bad = [], 0
    for path in ("/healthz", "/readyz"):
        try:
            code = client.probe(path)
        except ApiError as exc:
            err(str(exc))
            return EXIT_API
        ok = code == 200
        bad += not ok
        rows.append({"check": path, "http": code, "result": "ok" if ok else "FAIL"})
    emit(rows, cfg)
    return EXIT_FAIL if bad else EXIT_OK


def cmd_report(cfg: Config, file: Path, warn: float, crit: float) -> int:
    if not file.is_file():
        raise UsageError(f"no such file: {file}")
    try:
        with file.open(encoding="utf-8", errors="replace") as fh:
            report = summarise(fh)
        report["status"] = classify(report["error_rate_pct"], warn, crit)
    except ValueError as exc:
        raise UsageError(str(exc)) from exc
    shown = dict(report, status=paint(report["status"], report["status"])) if cfg.output == "table" else report
    emit(shown, cfg)
    return EXIT_FAIL if report["status"] == "CRIT" else EXIT_OK
