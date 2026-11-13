"""Stuck-order detector: PENDING orders older than a limit, read from the orders API.

TODO (you write this module). Keep the names and signatures; cli.py imports them.
"""

from datetime import datetime
from typing import Any

from brewops.checks import Result


class ApiError(Exception):
    """The orders API could not be read."""


def fetch_pending(api_url: str, token: str, timeout: float = 2.0) -> list[dict[str, Any]]:
    """GET {api_url}/orders?status=PENDING&page=N with the header "Authorization: Bearer <token>".

    Follow pagination: each answer is {"items": [...], "next_page": N or null}. Return all items.
    Raise ApiError for a connection problem or any HTTP status other than 200.
    """
    raise NotImplementedError


def find_stuck(orders: list[dict[str, Any]], now: datetime, max_age_minutes: int = 30) -> list[int]:
    """Sorted IDs of orders whose status is PENDING and whose created_at (ISO 8601, with zone) is at least
    max_age_minutes old at `now`. `now` is a parameter: never call the clock in here."""
    raise NotImplementedError


def stuck_result(orders: list[dict[str, Any]], now: datetime, max_age_minutes: int) -> Result:
    """Result named "stuck-orders": failing when find_stuck() returns anything.

    detail when failing: "2 PENDING over 30 min: [2003, 2005]"; when fine: "no PENDING order older than 30 min".
    """
    raise NotImplementedError
