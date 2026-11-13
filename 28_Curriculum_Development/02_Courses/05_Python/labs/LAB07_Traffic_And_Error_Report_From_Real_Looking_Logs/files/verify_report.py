"""Check the learner's traffic_report.py. Prints PASS/FAIL lines; exit 1 on any failure.

Usage: python3 verify_report.py PATH/TO/traffic_report.py ACCESS_LOG APP_LOG
Each report value is compared through a checksum: the first 16 hex digits of the SHA-256 of
json.dumps(value, sort_keys=True, separators=(",", ":")). The checksums are published in the lab README.
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

PUBLISHED = {
    ("access", "lines"): "f6a373140b8cd313",
    ("access", "parsed"): "60734f174b2035e5",
    ("access", "malformed"): "1a6562590ef19d10",
    ("access", "top_ips"): "e8400bdc434903e1",
    ("access", "top_5xx_paths"): "7f3f3792f263e391",
    ("access", "minutes"): "a4ff3ad278c7b057",
    ("access", "requests_per_minute_mean"): "7d325b2facf16bb2",
    ("access", "busiest_minute"): "2a8f8d9b30a53319",
    ("access", "worst_error_minute"): "4eed281e419b27ae",
    ("app", "lines"): "876c9b16254e157d",
    ("app", "parsed"): "5b48b8535aa9bf23",
    ("app", "malformed"): "d59eced1ded07f84",
    ("app", "errors_by_endpoint"): "5f7aacab209b6e52",
    ("app", "slowest_endpoint"): "1927c2f5eb022662",
}

script, access_log, app_log = sys.argv[1:4]
fails = 0


def report(ok: bool, text: str) -> None:
    global fails
    print(("PASS " if ok else "FAIL ") + text)
    fails += not ok


def checksum(value) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()[:16]


def run(access: str, app: str, out: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, script, access, app, "-o", out],
                          capture_output=True, text=True, timeout=300)


with tempfile.TemporaryDirectory() as tmp:
    out = os.path.join(tmp, "report.json")
    r = run(access_log, app_log, out)
    report(r.returncode == 0, f"traffic_report.py exits 0 on the lab logs (got {r.returncode}) {r.stderr.strip()[-300:]}")
    try:
        with open(out, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as exc:
        report(False, f"report.json could not be read: {exc}")
        data = {}
    for (section, key), want in PUBLISHED.items():
        value = data.get(section, {}).get(key, "<missing>")
        shown = json.dumps(value)
        shown = shown if len(shown) <= 70 else shown[:67] + "..."
        report(checksum(value) == want, f"{section}.{key} = {shown}")

    # Robustness: bad bytes, a blank line, truncated and wrong-shaped JSON must be counted, not fatal.
    good = ('203.0.113.5 - - [10/Nov/2026:13:00:01 +0000] "GET /api/orders/42 HTTP/1.1" 502 10 "-" "curl/8.5.0" 0.100\n'
            * 25).encode()
    bad_access = os.path.join(tmp, "messy-access.log")
    with open(bad_access, "wb") as f:
        f.write(good + b"\xff\xfe\x00 not a log line\n\n" + good[:40] + b"\n")
    bad_app = os.path.join(tmp, "messy-app.jsonl")
    with open(bad_app, "w", encoding="utf-8") as f:
        f.write('{"level":"ERROR","method":"GET","path":"/api/menu","status":500,"latency_ms":12}\n'
                '{"level":"INFO","method":"GET","path":"/api/menu","status":200,"latency_ms":8}\n'
                '{"level":"INFO","meth\n[1, 2, 3]\n{"level":"INFO"}\n')
    out2 = os.path.join(tmp, "messy.json")
    r = run(bad_access, bad_app, out2)
    report(r.returncode == 0, f"messy input does not crash the script (exit {r.returncode}) {r.stderr.strip()[-300:]}")
    try:
        with open(out2, encoding="utf-8") as f:
            messy = json.load(f)
    except (OSError, ValueError):
        messy = {}
    a, b = messy.get("access", {}), messy.get("app", {})
    report(a.get("parsed") == 25 and a.get("malformed") == 3,
           f"messy access log: 25 parsed, 3 malformed (got {a.get('parsed')}, {a.get('malformed')})")
    report(a.get("top_5xx_paths") == [["/api/orders/{id}", 25]],
           f"messy access log: 5xx path normalised to /api/orders/{{id}} (got {a.get('top_5xx_paths')})")
    report(b.get("parsed") == 2 and b.get("malformed") == 3,
           f"messy app log: 2 parsed, 3 malformed (got {b.get('parsed')}, {b.get('malformed')})")

sys.exit(1 if fails else 0)
