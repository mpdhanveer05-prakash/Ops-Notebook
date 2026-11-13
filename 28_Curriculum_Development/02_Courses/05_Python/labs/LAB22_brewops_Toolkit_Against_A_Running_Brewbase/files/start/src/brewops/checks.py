"""Health checks: one HTTP probe per service, run concurrently.

TODO (you write this module). Keep the names and signatures; cli.py imports them.
"""

from dataclasses import dataclass

from brewops.config import Service


@dataclass(frozen=True)
class Result:
    name: str
    ok: bool
    detail: str


def check_http(service: Service, timeout: float = 2.0) -> Result:
    """GET service.url. Healthy means an HTTP 2xx answer within `timeout` seconds.

    Never raise: a connection error or timeout is a failed Result whose detail starts with "unreachable".
    A non-2xx answer is a failed Result with detail "HTTP <status>".
    """
    raise NotImplementedError


def check_services(services: tuple[Service, ...], timeout: float = 2.0) -> list[Result]:
    """Probe all services (concurrency is your design choice, see lesson 22) and return the results
    in the configured order. An empty tuple gives an empty list."""
    raise NotImplementedError
