"""Stuck-order detector: PENDING orders older than a limit, read from the orders API."""

from datetime import datetime, timedelta
from typing import Any

import requests

from brewops.checks import Result


class ApiError(Exception):
    """The orders API could not be read."""


def fetch_pending(api_url: str, token: str, timeout: float = 2.0) -> list[dict[str, Any]]:
    """Return every PENDING order, following the API's page/next_page pagination."""
    orders: list[dict[str, Any]] = []
    page: int | None = 1
    headers = {"Authorization": f"Bearer {token}"}
    while page is not None:
        params: dict[str, str | int] = {"status": "PENDING", "page": page}
        try:
            r = requests.get(
                f"{api_url.rstrip('/')}/orders",
                params=params,
                headers=headers,
                timeout=timeout,
            )
        except requests.RequestException as exc:
            raise ApiError(f"orders API unreachable: {exc.__class__.__name__}") from exc
        if r.status_code != 200:
            raise ApiError(f"orders API returned HTTP {r.status_code}")
        body = r.json()
        orders.extend(body["items"])
        page = body.get("next_page")
    return orders


def find_stuck(orders: list[dict[str, Any]], now: datetime, max_age_minutes: int = 30) -> list[int]:
    """IDs of PENDING orders at least max_age_minutes old at `now` (aware datetime)."""
    limit = timedelta(minutes=max_age_minutes)
    stuck = []
    for order in orders:
        if order.get("status") != "PENDING":
            continue
        created = datetime.fromisoformat(order["created_at"])
        if now - created >= limit:
            stuck.append(int(order["id"]))
    return sorted(stuck)


def stuck_result(orders: list[dict[str, Any]], now: datetime, max_age_minutes: int) -> Result:
    ids = find_stuck(orders, now, max_age_minutes)
    if ids:
        return Result("stuck-orders", False, f"{len(ids)} PENDING over {max_age_minutes} min: {ids}")
    return Result("stuck-orders", True, f"no PENDING order older than {max_age_minutes} min")
