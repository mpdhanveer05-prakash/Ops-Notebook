"""Health checks: one HTTP probe per service, run concurrently."""

from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass

import requests

from brewops.config import Service


@dataclass(frozen=True)
class Result:
    name: str
    ok: bool
    detail: str


def check_http(service: Service, timeout: float = 2.0) -> Result:
    """GET the service URL; healthy means HTTP 2xx within the timeout. Never raises."""
    try:
        r = requests.get(service.url, timeout=timeout)
    except requests.RequestException as exc:
        return Result(service.name, False, f"unreachable: {exc.__class__.__name__}")
    if 200 <= r.status_code < 300:
        return Result(service.name, True, f"HTTP {r.status_code}")
    return Result(service.name, False, f"HTTP {r.status_code}")


def check_services(services: tuple[Service, ...], timeout: float = 2.0) -> list[Result]:
    """Probe every service in parallel; results keep the configured order."""
    if not services:
        return []
    with ThreadPoolExecutor(max_workers=min(8, len(services))) as pool:
        return list(pool.map(lambda s: check_http(s, timeout), services))
