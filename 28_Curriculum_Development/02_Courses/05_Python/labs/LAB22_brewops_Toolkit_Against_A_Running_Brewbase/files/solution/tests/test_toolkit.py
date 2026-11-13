"""Offline unit tests for brewops: no network, no real clock, no files outside tmp_path."""

from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
import responses

from brewops.checks import Result, check_http, check_services
from brewops.cli import main
from brewops.config import ConfigError, Service, load_config
from brewops.logs import log_result, summarise
from brewops.notifier import Deduper, notify
from brewops.stuck import ApiError, fetch_pending, find_stuck

NOW = datetime(2026, 11, 12, 2, 0, tzinfo=UTC)


def order(oid: int, age: timedelta, status: str = "PENDING") -> dict[str, object]:
    return {"id": oid, "status": status, "created_at": (NOW - age).isoformat()}


@pytest.mark.parametrize(
    ("age", "expected"),
    [(timedelta(minutes=29, seconds=59), []), (timedelta(minutes=30), [1]), (timedelta(minutes=30, seconds=1), [1])],
)
def test_find_stuck_boundary(age: timedelta, expected: list[int]) -> None:
    assert find_stuck([order(1, age)], NOW, 30) == expected


def test_find_stuck_ignores_other_statuses() -> None:
    assert find_stuck([order(1, timedelta(hours=5), "PAID")], NOW) == []


@responses.activate
def test_fetch_pending_follows_pages() -> None:
    url = "http://api.test/orders"
    responses.get(url, json={"items": [{"id": 1}], "next_page": 2})
    responses.get(url, json={"items": [{"id": 2}], "next_page": None})
    assert [o["id"] for o in fetch_pending("http://api.test", "t")] == [1, 2]


@responses.activate
def test_fetch_pending_api_error() -> None:
    responses.get("http://api.test/orders", status=503)
    with pytest.raises(ApiError, match="503"):
        fetch_pending("http://api.test", "t")


@responses.activate
def test_health_checks() -> None:
    responses.get("http://a.test/healthz", status=200)
    responses.get("http://b.test/healthz", status=500)
    ok, bad = check_services((Service("a", "http://a.test/healthz"), Service("b", "http://b.test/healthz")))
    assert ok.ok and not bad.ok and bad.detail == "HTTP 500"


@responses.activate
def test_unreachable_service_is_a_failed_check_not_an_exception() -> None:
    result = check_http(Service("x", "http://nothing.test/healthz"))  # no mock registered: ConnectionError
    assert not result.ok and result.detail.startswith("unreachable")


def test_log_report_counts_malformed_and_applies_threshold() -> None:
    line = '10.0.0.1 - - [12/Nov/2026:02:00:00 +0000] "GET / HTTP/1.1" {} 5 "-" "curl"'
    report = summarise([line.format(200), line.format(502), "junk", ""])
    assert report == {"requests": 2, "errors_5xx": 1, "error_rate_pct": 50.0, "malformed": 1}
    assert not log_result(report, 1.0).ok
    assert log_result({**report, "error_rate_pct": 1.0}, 1.0).ok  # exactly at the limit passes


def test_config_precedence(tmp_path: Path) -> None:
    f = tmp_path / "c.toml"
    f.write_text('api_url = "http://file.test"\nstuck_minutes = 10\n', encoding="utf-8")
    assert load_config(f, {}).api_url == "http://file.test"
    assert load_config(f, {"BREWOPS_API_URL": "http://env.test"}).api_url == "http://env.test"
    assert load_config(f, {}).stuck_minutes == 10
    with pytest.raises(ConfigError):
        load_config(tmp_path / "missing.toml", {})


def test_dedup_and_resolution(tmp_path: Path) -> None:
    state = tmp_path / "s.json"
    d = Deduper(state, repeat_minutes=60)
    assert d.should_send("a", NOW)
    d.mark_sent("a", NOW)
    assert not d.should_send("a", NOW + timedelta(minutes=59))
    assert d.should_send("a", NOW + timedelta(minutes=60))
    assert d.resolve_except(set()) == ["a"]
    assert d.should_send("a", NOW)


@responses.activate
def test_notify_sends_once(tmp_path: Path) -> None:
    responses.post("http://hook.test/hook", json={"ok": True})
    results = [Result("x", False, "down"), Result("y", True, "fine")]
    url, state = "http://hook.test/hook", tmp_path / "s.json"
    assert len(notify(results, url, Deduper(state, 60), NOW)) == 1
    assert notify(results, url, Deduper(state, 60), NOW + timedelta(minutes=5)) == []
    assert len(responses.calls) == 1


def test_cli_exit_codes(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.chdir(tmp_path)
    monkeypatch.delenv("BREWOPS_TOKEN", raising=False)
    assert main(["stuck"]) == 2  # no token
    assert main(["logs", "missing.log"]) == 2
    assert main(["health"]) == 0  # no services configured: nothing failing
