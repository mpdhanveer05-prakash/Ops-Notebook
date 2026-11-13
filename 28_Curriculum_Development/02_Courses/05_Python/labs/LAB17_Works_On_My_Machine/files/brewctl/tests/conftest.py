"""Shared fixtures for the brewctl tests."""

import pytest

GOOD = '10.0.0.7 - - [12/Nov/2026:02:00:01 +0000] "GET /orders HTTP/1.1" {status} 512 "-" "curl/8.5.0"'


@pytest.fixture
def make_log(tmp_path):
    """Write an access log with the given statuses (plus optional junk lines); return its path."""

    def _make(statuses, junk=0):
        lines = [GOOD.format(status=s) for s in statuses] + ["not a log line"] * junk
        path = tmp_path / "access.log"
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return path

    return _make


@pytest.fixture
def api_env(monkeypatch):
    """A fake API address and token, set the way an operator would set them."""
    monkeypatch.setenv("BREWCTL_TOKEN", "test-token")
    monkeypatch.setenv("BREWCTL_API", "http://orders.test")
    return "http://orders.test"
