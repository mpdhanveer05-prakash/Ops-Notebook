# C05-LAB07 Traffic and error report from real-looking logs

> Lesson: [C05-L07 Parsing logs with regular expressions](../../lessons/L07_Parsing_Logs_With_Regular_Expressions.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft (`setup.sh`, `solution.sh` and `check.sh` were run with CPython 3.13 on Windows under Git Bash and all 19 checks passed; not yet run on Ubuntu 24.04 or in CI)

## Objective

Parse a generated 50,050-line NGINX access log and a 20,000-line orders-api JSON log and produce a report of the top client IPs, the top 5xx paths, requests per minute, and the minute with the highest error rate. Success: every report value matches its published checksum, and malformed lines are counted, never fatal.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+. Free. Work in `~/c05-lab07`. The logs are about 10 MB in total and are generated, not downloaded.

## Prerequisites

- C05-L07 sections 4.1 to 4.7, 5.1 to 5.3 and 7.1 to 7.6; C05-L06 for reading files line by line.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | standard library only: `re`, `json`, `collections`, `datetime`, `argparse` |

## The data

`setup.sh` runs the shared generator and verifies the SHA-256 checksum of both files before you start:

- `logs/access.log`: 50,000 request lines in the Brewbase NGINX format (`combined` plus the request time at the end), one day (2026-11-10) of traffic, plus **50 malformed lines** mixed in (blank lines, binary garbage, requests logged as `"-"`). 50,050 lines in all.
- `logs/orders-api.jsonl`: 20,000 JSON lines such as `{"ts":"...","level":"ERROR","service":"orders-api","msg":"request failed","method":"GET","path":"/api/inventory","status":503,"latency_ms":220,"order":"BB-263200"}`, of which **40 are cut off** mid-record.

## What you will build

```text
traffic_report.py ACCESS_LOG APP_JSON_LOG [-o report.json]
  prints a short summary and writes report.json with this shape:

{ "access": { "lines", "parsed", "malformed",
              "top_ips":        [[ip, count], ... 5 entries],
              "top_5xx_paths":  [[normalised_path, count], ... 5 entries],
              "minutes", "requests_per_minute_mean" (1 decimal),
              "busiest_minute":     ["YYYY-MM-DDTHH:MM", requests],
              "worst_error_minute": {"minute", "requests", "errors_5xx", "error_rate" (3 decimals)} },
  "app":    { "lines", "parsed", "malformed",
              "errors_by_endpoint": {"METHOD /path": count, ...},
              "slowest_endpoint":   ["METHOD /path", average latency_ms (1 decimal)] } }
```

Rules the checksums depend on:

- A line is **malformed** when it does not fully match your access-log pattern (use `fullmatch`). Count it; do not stop.
- **Normalise paths** before counting 5xx: drop the query string (`?...`) and replace each numeric path segment with `{id}` (`/api/orders/1042` becomes `/api/orders/{id}`).
- A **5xx** is a status from 500 to 599.
- A minute's key is the request time converted with `strptime("%d/%b/%Y:%H:%M:%S %z")`, written `YYYY-MM-DDTHH:MM`.
- **Top-N** lists have 5 entries, sorted by count descending and then by key ascending (a deterministic tie-break).
- **Worst error minute:** the highest `errors_5xx / requests`, considering only minutes with at least 20 requests; on a tie the earliest minute.
- **Busiest minute:** the most requests; on a tie the earliest.
- `requests_per_minute_mean` is `parsed / minutes` over the minutes that had at least one parsed request.
- App log: a line is malformed if it is not a JSON object with `method`, `path` and an integer-convertible `latency_ms`. `errors_by_endpoint` counts records with `level == "ERROR"`, keyed `"METHOD /path"` (no normalisation). `slowest_endpoint` is the key with the highest **average** latency (ties by key).

## Steps

1. **Set up:** `bash setup.sh`. It prints `access.log: OK` and `orders-api.jsonl: OK` when the checksums match, and the line counts.
2. **Look at the data:** `head -3 ~/c05-lab07/logs/access.log`; `grep -n -v '^[0-9]' ~/c05-lab07/logs/access.log | head`; `head -2 ~/c05-lab07/logs/orders-api.jsonl`.
3. **Write the parser first** (`parse(line)` returning a dictionary or `None`) and try it in the REPL on the first lines and on a malformed one. Compile the pattern once at module level.
4. **Access report:** loop over the file with `errors="replace"`; count malformed lines; update `Counter` objects for IPs, 5xx paths, requests per minute and errors per minute; compute the busiest and worst-error minutes.
5. **App report:** `json.loads` per line inside `try`/`except` for the expected exceptions.
6. **Output:** `argparse` for the two input files and `-o` (default `report.json`); write JSON with `json.dump(report, f, indent=2)` and print a short summary.
7. **Try it:** `python3 ~/c05-lab07/traffic_report.py ~/c05-lab07/logs/access.log ~/c05-lab07/logs/orders-api.jsonl`. It should take a few seconds.
8. **Check:** `bash check.sh`.

## Validation

`check.sh` runs your script on the lab logs and compares each value of the report with the first 16 hex digits of the SHA-256 of its canonical JSON (`json.dumps(value, sort_keys=True, separators=(",", ":"))`), so the expected values are published without giving them away:

| Report value | Checksum |
|---|---|
| `access.lines` | `f6a373140b8cd313` |
| `access.parsed` | `60734f174b2035e5` |
| `access.malformed` | `1a6562590ef19d10` |
| `access.top_ips` | `e8400bdc434903e1` |
| `access.top_5xx_paths` | `7f3f3792f263e391` |
| `access.minutes` | `a4ff3ad278c7b057` |
| `access.requests_per_minute_mean` | `7d325b2facf16bb2` |
| `access.busiest_minute` | `2a8f8d9b30a53319` |
| `access.worst_error_minute` | `4eed281e419b27ae` |
| `app.lines` | `876c9b16254e157d` |
| `app.parsed` | `5b48b8535aa9bf23` |
| `app.malformed` | `d59eced1ded07f84` |
| `app.errors_by_endpoint` | `5f7aacab209b6e52` |
| `app.slowest_endpoint` | `1927c2f5eb022662` |

It then feeds your script a small messy input (invalid bytes, a blank line, a truncated line, a JSON array and an object without the needed fields) and requires that it exits 0 and reports 25 parsed and 3 malformed access lines, a 5xx path normalised to `/api/orders/{id}`, and 2 parsed and 3 malformed app lines. Each result prints `PASS` or `FAIL`; the script exits non-zero if any fails.

You can compute a checksum yourself to debug one value: `python3 -c "import hashlib, json; print(hashlib.sha256(json.dumps(VALUE, sort_keys=True, separators=(',', ':')).encode()).hexdigest()[:16])"`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `access.malformed` is 0 or differs from 50 | `search` instead of `fullmatch`, or too loose a pattern | `fullmatch` on the line without its newline |
| Only `access.top_5xx_paths` fails | IDs or the query string not normalised, or 4xx counted | Drop `?...`, replace `/\d+` with `/{id}`, count only 500 to 599 |
| `worst_error_minute` fails | No minimum of 20 requests, wrong tie rule, or rate rounded too early | Filter first, break ties towards the earliest minute, round at the end |
| `requests_per_minute_mean` fails | Divided by 1,440 or by lines instead of parsed requests over observed minutes | `parsed / len(per_minute)` rounded to 1 decimal |
| Minute keys differ | Local time or an offset ignored | Parse with `%z`; format `%Y-%m-%dT%H:%M` |
| `UnicodeDecodeError` | Garbage bytes in the file | `open(..., encoding="utf-8", errors="replace")` |
| `JSONDecodeError` traceback | Truncated lines not caught | `try/except (json.JSONDecodeError, KeyError, TypeError, ValueError)` around the whole record handling |
| `TypeError` on `[1, 2, 3]` or an object missing keys | The messy-input test | The same `except` clause; count as malformed |
| `ValueError: invalid literal for int()` | Converting the `-` in the size field | The size group is `\d+\|-`; you do not need the size at all in this report |
| Slow run (minutes) | Pattern recompiled per line or nested quantifiers | Compile once; use `[^"]*`, `\S+` |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab07`; `bash check.sh --cleaned` confirms. Keep `traffic_report.py` for C05-LAB09 and later labs.

## Stretch goals

- Add the 95th percentile of `$request_time` per endpoint using `sorted` and an index.
- Add a `--format text|json` option and an exit code that is 1 when the worst minute's error rate exceeds 20 %.
- Treat the 13 `"-"` requests (status 400) as their own category and report them separately from the other malformed lines.
- Time your parser with `time.perf_counter()`; try an equivalent `split()`-based parser and compare speed and correctness.
