"""Webhook alerts with deduplication: tell people once per problem, not once per run."""

import json
import time
from datetime import datetime, timedelta
from pathlib import Path

import requests

from brewops.checks import Result


class Deduper:
    """Remembers which problems were already announced, in a small JSON file."""

    def __init__(self, path: Path, repeat_minutes: int) -> None:
        self.path = path
        self.repeat = timedelta(minutes=repeat_minutes)
        self.sent: dict[str, str] = {}
        try:
            loaded = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                self.sent = {str(k): str(v) for k, v in loaded.items()}
        except (OSError, ValueError):
            pass  # no state yet, or a corrupt file: start clean (worst case: one repeated alert)

    def should_send(self, key: str, now: datetime) -> bool:
        last = self.sent.get(key)
        return last is None or now - datetime.fromisoformat(last) >= self.repeat

    def mark_sent(self, key: str, now: datetime) -> None:
        self.sent[key] = now.isoformat()

    def resolve_except(self, active_keys: set[str]) -> list[str]:
        """Forget problems that are no longer active, so a recurrence alerts again. Returns the cleared keys."""
        cleared = [k for k in self.sent if k not in active_keys]
        for k in cleared:
            del self.sent[k]
        return cleared

    def save(self) -> None:
        tmp = self.path.with_name(self.path.name + ".tmp")
        tmp.write_text(json.dumps(self.sent, indent=2) + "\n", encoding="utf-8")
        tmp.replace(self.path)


def send_webhook(url: str, text: str, retries: int = 3, timeout: float = 2.0, pause: float = 0.5) -> bool:
    """POST {"text": ...}. Retry connection errors and 5xx; give up quietly (return False) after `retries`."""
    for attempt in range(1, retries + 1):
        try:
            r = requests.post(url, json={"text": text}, timeout=timeout)
            if r.status_code < 500:
                return r.status_code < 300
        except requests.RequestException:
            pass
        if attempt < retries:
            time.sleep(pause * attempt)
    return False


def notify(results: list[Result], url: str, deduper: Deduper, now: datetime) -> list[str]:
    """Send one webhook message per newly failing check; return the messages that were delivered."""
    failing = [r for r in results if not r.ok]
    delivered: list[str] = []
    for r in failing:
        if not deduper.should_send(r.name, now):
            continue
        text = f"[brewops] {r.name} is failing: {r.detail}"
        if url and send_webhook(url, text):
            deduper.mark_sent(r.name, now)
            delivered.append(text)
    deduper.resolve_except({r.name for r in failing})
    deduper.save()
    return delivered
