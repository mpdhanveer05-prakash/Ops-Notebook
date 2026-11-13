"""Webhook alerts with deduplication: tell people once per problem, not once per run.

TODO (you write this module). Keep the names and signatures; cli.py imports them.
"""

from datetime import datetime
from pathlib import Path

from brewops.checks import Result


class Deduper:
    """Remembers which problems were already announced, in a small JSON file {check name: ISO time sent}."""

    def __init__(self, path: Path, repeat_minutes: int) -> None:
        """Load the state file if it exists. A missing or corrupt file means "nothing sent yet", not a crash."""
        raise NotImplementedError

    def should_send(self, key: str, now: datetime) -> bool:
        """True when `key` was never sent, or was last sent at least repeat_minutes ago."""
        raise NotImplementedError

    def mark_sent(self, key: str, now: datetime) -> None:
        raise NotImplementedError

    def resolve_except(self, active_keys: set[str]) -> list[str]:
        """Forget every key not in active_keys (the problem went away), so a recurrence alerts again.
        Return the keys that were forgotten."""
        raise NotImplementedError

    def save(self) -> None:
        """Write the state file (write a temporary file next to it, then replace, so it is never half-written)."""
        raise NotImplementedError


def send_webhook(url: str, text: str, retries: int = 3, timeout: float = 2.0, pause: float = 0.5) -> bool:
    """POST {"text": text} as JSON. Retry on connection errors and HTTP 5xx with a growing pause (pause * attempt).
    Return True on a 2xx answer, False when it did not work; never raise."""
    raise NotImplementedError


def notify(results: list[Result], url: str, deduper: Deduper, now: datetime) -> list[str]:
    """For every failing Result that deduper.should_send() allows, send "[brewops] <name> is failing: <detail>".
    Mark it sent only if the delivery worked. Then resolve_except() the names still failing and save().
    Return the messages that were delivered. An empty url means "alerts disabled": deliver nothing."""
    raise NotImplementedError
