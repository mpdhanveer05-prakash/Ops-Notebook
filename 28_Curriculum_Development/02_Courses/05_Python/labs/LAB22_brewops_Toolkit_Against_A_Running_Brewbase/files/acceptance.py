#!/usr/bin/env python3
"""Acceptance suite for brewops (C05-LAB22). Starts the single-file mock Brewbase, runs the brewops CLI against it.

Usage: python acceptance.py [--base-port 18080]     (run with the interpreter that has brewops installed)
Prints PASS/FAIL lines; exit status is 0 only if every criterion passes. Standard library only.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
FAILS = []


def check(ok, text):
    print(("PASS " if ok else "FAIL ") + text)
    if not ok:
        FAILS.append(text)


def http(method, url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3) as r:
        return json.loads(r.read() or b"{}")


def write_config(path, port, state):
    svc = [("orders-api", port, "/healthz"), ("orders-api-ready", port, "/readyz"),
           ("kitchen-worker", port + 1, "/healthz"), ("storefront", port + 2, "/healthz")]
    lines = [f'api_url = "http://127.0.0.1:{port}"', f'state_file = "{state.as_posix()}"', "stuck_minutes = 30",
             "max_error_rate = 1.0", "repeat_minutes = 60", "timeout_seconds = 2.0", ""]
    for name, p, path_ in svc:
        lines += ["[[services]]", f'name = "{name}"', f'url = "http://127.0.0.1:{p}{path_}"', ""]
    path.write_text("\n".join(lines), encoding="utf-8")


def make_log(path, errors):
    good = '10.0.0.{n} - - [12/Nov/2026:02:00:{s:02d} +0000] "GET /menu HTTP/1.1" {st} 512 "-" "curl/8.5.0"'
    rows = [good.format(n=i % 250, s=i % 60, st=500 if i < errors else 200) for i in range(200)]
    path.write_text("\n".join(rows) + "\nnot a log line\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-port", type=int, default=18080)
    port = ap.parse_args().base_port
    work = Path(tempfile.mkdtemp(prefix="brewops-accept-"))
    cfg, state = work / "brewops.toml", work / "state.json"
    write_config(cfg, port, state)
    make_log(work / "ok.log", 2)
    make_log(work / "bad.log", 10)
    env = {**os.environ, "BREWOPS_TOKEN": "lab-token-123",
           "BREWOPS_WEBHOOK_URL": f"http://127.0.0.1:{port + 3}/hook"}

    def brewops(*args, extra_env=None):
        p = subprocess.run([sys.executable, "-m", "brewops.cli", "--config", str(cfg), *args], cwd=work,
                           env={**env, **(extra_env or {})}, capture_output=True, text=True, timeout=60)
        return p.returncode, p.stdout, p.stderr

    mock = subprocess.Popen([sys.executable, str(HERE / "mock_brewbase.py"), "--base-port", str(port)],
                            stdout=subprocess.PIPE, text=True)
    try:
        assert mock.stdout is not None and "ready" in mock.stdout.readline()
        sink, switches = f"http://127.0.0.1:{port + 3}/messages", f"http://127.0.0.1:{port + 3}/admin/switches"

        rc, out, _ = brewops("health")
        check(rc == 0 and out.count("OK") == 4, "healthy Brewbase: health exits 0 and reports four OK services")

        http("POST", switches, {"DROP_READINESS": True})
        rc, out, _ = brewops("health")
        check(rc == 1 and "FAIL orders-api-ready" in out, "DROP_READINESS: health exits 1 and names orders-api-ready")
        http("POST", switches, {"DROP_READINESS": False, "WORKER_CRASH_RATE": 1.0})
        rc, out, _ = brewops("health")
        check(rc == 1 and "FAIL kitchen-worker" in out, "WORKER_CRASH_RATE=1: health exits 1 and names kitchen-worker")
        http("POST", switches, {"WORKER_CRASH_RATE": 0.0})

        rc, out, _ = brewops("--output", "json", "stuck")
        try:
            data = json.loads(out)
        except ValueError:
            data = []
        names_ok = bool(data) and data[0]["name"] == "stuck-orders" and not data[0]["ok"]
        check(rc == 1 and names_ok and "[2003, 2005]" in out, "stuck: exits 1 and finds orders 2003 and 2005 across pages")
        rc, _, err = brewops("stuck", extra_env={"BREWOPS_TOKEN": ""})
        check(rc == 2 and "BREWOPS_TOKEN" in err, "stuck without a token: exits 2 with a clear message")
        rc, _, _ = brewops("stuck", extra_env={"BREWOPS_API_URL": "http://127.0.0.1:1"})
        check(rc == 1, "stuck with the API unreachable: exits 1 (a failed check, not a crash)")

        rc, out, _ = brewops("logs", str(work / "ok.log"))
        check(rc == 0 and "2 5xx in 200 requests (1.0%)" in out and "1 malformed" in out,
              "logs: 1.0% on the sample is at the limit and passes; malformed line counted")
        rc, out, _ = brewops("logs", str(work / "bad.log"))
        check(rc == 1 and "(5.0%)" in out, "logs: 5% errors exits 1")
        rc, _, _ = brewops("logs", str(work / "missing.log"))
        check(rc == 2, "logs: missing file exits 2")

        http("DELETE", sink)
        state.unlink(missing_ok=True)
        http("POST", switches, {"DROP_READINESS": True, "WORKER_CRASH_RATE": 1.0})
        rc, _, _ = brewops("run")
        msgs = http("GET", sink)
        texts = " ".join(m.get("text", "") for m in msgs)
        check(rc == 1 and "orders-api-ready" in texts and "kitchen-worker" in texts and "stuck-orders" in texts,
              "run with both failure switches on: alerts for readiness, worker and stuck orders")
        before = len(msgs)
        brewops("run")
        check(len(http("GET", sink)) == before, "run again: no duplicate alerts (deduplication)")

        http("POST", switches, {"DROP_READINESS": False, "WORKER_CRASH_RATE": 0.0})
        brewops("run", "--log", str(work / "ok.log"))
        check(len(http("GET", sink)) == before, "recovery run sends no new alert and clears the readiness state")
        http("POST", switches, {"DROP_READINESS": True})
        brewops("run")
        check(len(http("GET", sink)) == before + 1, "a recurrence after recovery alerts again")

        state.unlink(missing_ok=True)
        rc, _, err = brewops("run", extra_env={"BREWOPS_WEBHOOK_URL": f"http://127.0.0.1:{port + 3}/nope"})
        check(rc in (0, 1), "unreachable or failing webhook never crashes the run")
        rc, out, _ = brewops("--version")
        check(rc == 0 and out.startswith("brewops "), "--version prints the package version")
    finally:
        mock.terminate()
        try:
            mock.wait(timeout=5)
        except subprocess.TimeoutExpired:
            mock.kill()
        time.sleep(0.1)
    print(f"{len(FAILS)} failing criteria" if FAILS else "all acceptance criteria passed")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
