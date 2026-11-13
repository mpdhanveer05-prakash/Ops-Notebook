"""Parse NGINX access logs (combined format) and summarise them."""

import re
from collections import Counter
from collections.abc import Iterable

LINE = re.compile(
    r'(?P<ip>\S+) \S+ \S+ \[(?P<time>[^\]]+)\] "(?P<method>[A-Z]+) (?P<path>\S+) [^"]*" '
    r"(?P<status>\d{3}) (?P<size>\d+|-)"
)


def parse_line(line: str) -> dict | None:
    """Return the fields of one log line, or None if the line is malformed."""
    m = LINE.match(line)
    if m is None:
        return None
    rec = m.groupdict()
    rec["status"] = int(rec["status"])
    rec["size"] = 0 if rec["size"] == "-" else int(rec["size"])
    return rec


def summarise(lines: Iterable[str], top: int = 3) -> dict:
    """Count requests, 5xx errors and malformed lines; list the busiest paths."""
    total = errors = malformed = 0
    paths: Counter[str] = Counter()
    for line in lines:
        if not line.strip():
            continue
        rec = parse_line(line)
        if rec is None:
            malformed += 1
            continue
        total += 1
        paths[rec["path"]] += 1
        if rec["status"] >= 500:
            errors += 1
    rate = round(100 * errors / total, 2) if total else 0.0
    return {
        "requests": total,
        "errors_5xx": errors,
        "error_rate_pct": rate,
        "malformed": malformed,
        "top_paths": paths.most_common(top),
    }
