"""Log report: count requests and 5xx responses in an NGINX access log.

TODO (you write this module). Keep the names and signatures; cli.py imports them.
"""

from collections.abc import Iterable
from typing import Any

from brewops.checks import Result


def summarise(lines: Iterable[str]) -> dict[str, Any]:
    """Return {"requests", "errors_5xx", "error_rate_pct", "malformed"} for an access log in NGINX combined format
    (client - - [time] "METHOD /path HTTP/1.1" status size ...).

    Blank lines are ignored; lines that do not parse are counted in "malformed" and are not fatal.
    error_rate_pct is round(100 * errors_5xx / requests, 2), or 0.0 when there are no requests.
    """
    raise NotImplementedError


def log_result(report: dict[str, Any], max_error_rate: float) -> Result:
    """Result named "log-errors"; ok is True when error_rate_pct <= max_error_rate (the limit itself passes).

    detail looks like: "2 5xx in 200 requests (1.0%), 1 malformed"
    """
    raise NotImplementedError
