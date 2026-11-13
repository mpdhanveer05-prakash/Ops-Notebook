"""Log report: count requests and 5xx responses in an NGINX access log."""

import re
from collections.abc import Iterable
from typing import Any

from brewops.checks import Result

LINE = re.compile(r'^\S+ \S+ \S+ \[[^\]]+\] "(?P<method>[A-Z]+) (?P<path>\S+) [^"]*" (?P<status>\d{3}) ')


def summarise(lines: Iterable[str]) -> dict[str, Any]:
    requests = errors = malformed = 0
    for raw in lines:
        raw = raw.strip()
        if not raw:
            continue
        m = LINE.match(raw)
        if m is None:
            malformed += 1
            continue
        requests += 1
        if m.group("status").startswith("5"):
            errors += 1
    rate = round(100.0 * errors / requests, 2) if requests else 0.0
    return {"requests": requests, "errors_5xx": errors, "error_rate_pct": rate, "malformed": malformed}


def log_result(report: dict[str, Any], max_error_rate: float) -> Result:
    """Turn a report into a Result: failing when the 5xx rate is above max_error_rate percent."""
    rate = report["error_rate_pct"]
    detail = f"{report['errors_5xx']} 5xx in {report['requests']} requests ({rate}%), {report['malformed']} malformed"
    return Result("log-errors", rate <= max_error_rate, detail)
