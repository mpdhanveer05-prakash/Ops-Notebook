# C05-L15 Command-line tools with argparse and Typer: reference solution

Verified on 2026-11-13 with CPython 3.13.17, requests 2.34.2 and Typer 0.29.1, on top of the LAB15 solution files (`core.py`, `cli.py`) and the mock orders-api, by running the extended contract script (all checks passed) and by hand.

## 1. The new command

Add to `src/brewctl/core.py` (and change the import line to `from brewctl.logparse import parse_line, summarise`):

```python
def cmd_errors(cfg: Config, file: str, limit: int, stdin=None) -> int:
    """List 5xx requests from a log (FILE or - for stdin). Exit 1 if any were found, 0 if none."""
    if limit < 1:
        raise UsageError("--limit must be at least 1")
    if file == "-":
        lines = (stdin or sys.stdin).read().splitlines()
    else:
        path = Path(file)
        if not path.is_file():
            raise UsageError(f"no such file: {path}")
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    found = [r for r in map(parse_line, lines) if r and r["status"] >= 500]
    rows = [{"time": r["time"], "status": r["status"], "path": r["path"]} for r in found[:limit]]
    if rows:
        emit(rows, cfg)
    elif cfg.output == "json":
        emit([], cfg)
    return EXIT_FAIL if found else EXIT_OK
```

In `src/brewctl/cli.py`, import `cmd_errors`, add the subparser next to `report` and one branch in `main`:

```python
    le = lsub.add_parser("errors", help="list 5xx requests (exit 1 if there are any)")
    le.add_argument("file", help="access log, or - for stdin")
    le.add_argument("--limit", type=int, default=20, help="show at most this many (default 20)")
```

```python
        if args.action == "errors":
            return cmd_errors(cfg, args.file, args.limit)
        return cmd_report(cfg, args.file, args.warn, args.crit)
```

Observed behaviour against the lab's `data/access.log` (two 5xx lines):

```text
TIME                        STATUS  PATH
12/Nov/2026:02:01:13 +0000  500     /orders
12/Nov/2026:02:02:30 +0000  500     /healthz
exit 1
```

With `--output json --limit 1` the output is a one-element JSON list and the exit code is still 1, because the log does contain a 5xx request that `--limit` merely hides from the display. A missing file and `--limit 0` give `brewctl: ...` on stderr and exit 2.

## 2. Contract checks to append to `contract.sh` (before the final summary lines)

```bash
# --- logs errors (assignment) ---
log5xx=$tmp/with5xx.log; log2xx=$tmp/clean.log
printf '10.0.0.1 - - [12/Nov/2026:02:00:00 +0000] "GET /orders HTTP/1.1" 500 10 "-" "curl"\n10.0.0.2 - - [12/Nov/2026:02:00:01 +0000] "GET /menu HTTP/1.1" 200 10 "-" "curl"\n' >"$log5xx"
printf '10.0.0.2 - - [12/Nov/2026:02:00:01 +0000] "GET /menu HTTP/1.1" 200 10 "-" "curl"\n' >"$log2xx"
expect "logs errors finds a 5xx" 1 logs errors "$log5xx"
expect "logs errors on a clean log" 0 --output json logs errors "$log2xx"
DESC="clean log gives []"; ok "$py" -c 'import json,sys; assert json.load(open(sys.argv[1])) == []' "$tmp/out"
expect "logs errors --limit 0 is bad input" 2 logs errors "$log5xx" --limit 0
expect "logs errors missing file" 2 logs errors /nonexistent.log
printf '%s' "$(cat "$log5xx")" | $cmd logs errors - >"$tmp/out" 2>"$tmp/err"; got=$?
if [[ $got -eq 1 ]]; then echo "PASS logs errors reads stdin (exit 1)"; else echo "FAIL logs errors stdin: exit $got"; fails=$((fails + 1)); fi
```

## Marking notes

- **Streams and format (25 %):** table by default, one JSON document with `--output json`, `[]` for an empty JSON result, messages only on stderr.
- **Exit codes (30 %):** 1 when any 5xx exists (even if `--limit` hides it), 0 when none, 2 for a missing file or `--limit` below 1.
- **stdin (15 %):** `-` reads the log from standard input.
- **Design (20 %):** logic in `core.py`, no `sys.exit` outside the `__main__` guard, no new argparse defaults that would bypass the config object, `--help` shows the new command.
- **Contract script (10 %):** at least four of the listed cases are automated.
- Common errors: returning 1 based on the displayed rows instead of all matches; declaring `file` with `type=Path` so that `-` becomes a relative path named `-`; printing a "no errors found" sentence on stdout in JSON mode; reading the whole file with the default encoding and failing on non-UTF-8 bytes.
