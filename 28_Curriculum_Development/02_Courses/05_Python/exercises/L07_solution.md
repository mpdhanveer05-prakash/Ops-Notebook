# C05-L07 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Summarise a mixed text/JSON orders-api log.  Usage: error_digest.py LOGFILE"""
import json
import re
import sys
from collections import Counter

TEXT = re.compile(
    r"(?P<date>\d{4}-\d\d-\d\d) (?P<hour>\d\d):\d\d:\d\d,\d{3} "
    r"(?P<level>[A-Z]+) (?P<service>\S+) (?P<msg>.*?) "
    r"order=(?P<order>\S+) attempt=(?P<attempt>\d+) duration=(?P<ms>\d+)ms"
)
ISO_HOUR = re.compile(r"(?P<date>\d{4}-\d\d-\d\d)T(?P<hour>\d\d):")


def parse(line: str) -> dict | None:
    """Return {'hour','level','msg','ms'} for a text or JSON log line, or None if malformed."""
    s = line.strip()
    if s.startswith("{"):
        try:
            d = json.loads(s)
            m = ISO_HOUR.match(d["ts"])
            return {"hour": f"{m['date']} {m['hour']}:00", "level": d["level"],
                    "msg": d["msg"], "ms": int(d["duration_ms"])}
        except (json.JSONDecodeError, KeyError, TypeError, ValueError, AttributeError):
            return None
    m = TEXT.fullmatch(s)
    if not m:
        return None
    return {"hour": f"{m['date']} {m['hour']}:00", "level": m["level"],
            "msg": m["msg"], "ms": int(m["ms"])}


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: error_digest.py LOGFILE", file=sys.stderr)
        return 2
    levels, messages, errors_per_hour = Counter(), Counter(), Counter()
    slowest = None
    total = bad = 0
    with open(argv[0], encoding="utf-8", errors="replace") as f:
        for line in f:
            total += 1
            rec = parse(line)
            if rec is None:
                bad += 1
                continue
            levels[rec["level"]] += 1
            if rec["level"] == "ERROR":
                messages[rec["msg"]] += 1
                errors_per_hour[rec["hour"]] += 1
            if slowest is None or rec["ms"] > slowest["ms"]:
                slowest = rec
    print(f"lines: {total}, parsed: {total - bad}, malformed: {bad}")
    print("levels:", " ".join(f"{k}={v}" for k, v in sorted(levels.items())))
    print("top errors:")
    for msg, n in sorted(messages.items(), key=lambda kv: (-kv[1], kv[0]))[:3]:
        print(f"  {n} x {msg}")
    print("errors per hour:", ", ".join(f"{h} {n}" for h, n in sorted(errors_per_hour.items())))
    if slowest:
        print(f"slowest: {slowest['ms']} ms ({slowest['msg']})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
```

Run on the sample (CPython 3.13):

```text
$ python3 error_digest.py sample.log
lines: 14, parsed: 11, malformed: 3
levels: ERROR=7 INFO=3 WARN=1
top errors:
  5 x payment gateway timeout
  2 x inventory lookup failed
errors per hour: 2026-11-13 10:00 2, 2026-11-13 11:00 3, 2026-11-13 12:00 2
slowest: 5012 ms (payment gateway timeout)
$ python3 error_digest.py; echo "exit $?"
usage: error_digest.py LOGFILE
exit 2
```

Hand check: ERROR lines are 1, 3, 7, 9, 10, 13 and 14 (seven); `payment gateway timeout` appears on lines 1, 3, 9, 10 and 13 (five) and `inventory lookup failed` on 7 and 14; errors per hour are lines 1 and 3 (10:00), 7, 9 and 10 (11:00), 13 and 14 (12:00); the blank line, the traceback line and the truncated JSON line are the three malformed ones. A hostile test line with 50,000 characters after `order=` was added and the script finished in about 0.3 s: the text pattern uses `\S+` and a lazy `.*?` with literal anchors, so it cannot backtrack exponentially.

## Marking notes

- `parse` is separate from aggregation and returns the same dictionary shape for both formats; `None` for blank, traceback and truncated JSON lines.
- A compiled pattern with named groups and `fullmatch`; raw strings; JSON handled by `json.loads`, not by regex.
- Only specific exceptions are caught in the JSON branch (`JSONDecodeError`, `KeyError`, ...), not a bare `except`.
- `ms` is an `int`, so the slowest record is compared numerically (as text `"999"` would beat `"5012"`).
- Deterministic output: levels and hours sorted, errors ranked by `(-count, message)`.
- Malformed lines are counted and the script exits 0; wrong argument count gives exit 2 on stderr.
- Reject a solution that reads the whole file with `read()`, that stops on the first bad line, or that uses nested quantifiers.
