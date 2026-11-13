import json

import pytest
import responses

from brewctl.cli import main


def test_version(capsys):
    with pytest.raises(SystemExit) as info:
        main(["--version"])
    assert info.value.code == 0
    assert capsys.readouterr().out.startswith("brewctl ")


def test_bad_input_exits_2():
    with pytest.raises(SystemExit) as info:
        main(["orders", "cancel", "not-a-number"])
    assert info.value.code == 2


def test_logs_report_missing_file(tmp_path, capsys):
    assert main(["logs", "report", str(tmp_path / "nope.log")]) == 2
    assert "no such file" in capsys.readouterr().err


@pytest.mark.parametrize(("statuses", "code", "status"), [
    ([200] * 100, 0, "OK"),
    ([500] + [200] * 99, 0, "WARN"),       # exactly 1 percent: WARN, still exit 0
    ([500] * 5 + [200] * 95, 1, "CRIT"),   # exactly 5 percent: CRIT, exit 1
])
def test_logs_report_thresholds(make_log, capsys, statuses, code, status):
    path = make_log(statuses, junk=2)
    assert main(["--output", "json", "logs", "report", str(path)]) == code
    report = json.loads(capsys.readouterr().out)
    assert report["status"] == status
    assert report["malformed"] == 2


def test_logs_report_bad_thresholds(make_log):
    assert main(["logs", "report", str(make_log([200])), "--warn", "9", "--crit", "2"]) == 2


def test_orders_needs_token(monkeypatch, capsys):
    monkeypatch.delenv("BREWCTL_TOKEN", raising=False)
    assert main(["orders", "list"]) == 2
    assert "BREWCTL_TOKEN" in capsys.readouterr().err


@responses.activate
def test_orders_list_text(api_env, capsys):
    responses.get(f"{api_env}/orders", json={"items": [{"id": 1, "status": "PENDING"}], "next_page": None})
    assert main(["orders", "list"]) == 0
    assert "id=1  status=PENDING" in capsys.readouterr().out


@responses.activate
def test_orders_list_api_down(api_env):
    responses.get(f"{api_env}/orders", status=502)
    assert main(["orders", "list"]) == 3


@responses.activate
@pytest.mark.parametrize(("codes", "exit_code"), [((200, 200), 0), ((200, 409), 1), ((500, 409), 3)])
def test_cancel_exit_codes(api_env, capsys, codes, exit_code):
    for oid, code in zip((1, 2), codes):
        responses.post(f"{api_env}/orders/{oid}/cancel", status=code, json={"id": oid})
    assert main(["--output", "json", "orders", "cancel", "1", "2"]) == exit_code
    assert len(json.loads(capsys.readouterr().out)) == 2
