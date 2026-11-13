#!/usr/bin/env bash
# C05-LAB07 reference solution: writes ~/c05-lab07/traffic_report.py.
set -euo pipefail
work="$HOME/c05-lab07"
mkdir -p "$work"
cat > "$work/traffic_report.py" <<'PYEOF'
#!/usr/bin/env python3
"""Build a traffic and error report from the Brewbase NGINX access log and the orders-api JSON log.

Usage: traffic_report.py ACCESS_LOG APP_JSON_LOG [-o report.json]
Malformed lines are counted, never fatal.
"""
import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from datetime import datetime

# NGINX "combined" format plus $request_time at the end (the Brewbase log_format).
ACCESS_RE = re.compile(
    r'(?P<ip>\S+) \S+ \S+ \[(?P<time>[^\]]+)\] '
    r'"(?P<method>[A-Z]+) (?P<path>\S+) (?P<proto>HTTP/[0-9.]+)" '
    r'(?P<status>\d{3}) (?P<size>\d+|-) "(?P<referer>[^"]*)" "(?P<agent>[^"]*)" '
    r'(?P<rt>\d+\.\d+)'
)
ID_RE = re.compile(r"/\d+(?=/|$)")
MIN_REQUESTS = 20          # ignore minutes with too little traffic for a meaningful error rate


def normalise(path: str) -> str:
    """Drop the query string and replace numeric path segments with {id}."""
    return ID_RE.sub("/{id}", path.partition("?")[0])


def top(counter: Counter, n: int = 5) -> list:
    """The n largest entries, ties broken by key so the result is deterministic."""
    return [list(item) for item in sorted(counter.items(), key=lambda kv: (-kv[1], kv[0]))[:n]]


def access_report(path: str) -> dict:
    lines = malformed = 0
    ips, paths_5xx = Counter(), Counter()
    per_minute, errors_per_minute = Counter(), Counter()
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            lines += 1
            m = ACCESS_RE.fullmatch(line.rstrip("\n"))
            if not m:
                malformed += 1
                continue
            minute = datetime.strptime(m["time"], "%d/%b/%Y:%H:%M:%S %z").strftime("%Y-%m-%dT%H:%M")
            ips[m["ip"]] += 1
            per_minute[minute] += 1
            if m["status"].startswith("5"):
                paths_5xx[normalise(m["path"])] += 1
                errors_per_minute[minute] += 1
    busiest = min(per_minute.items(), key=lambda kv: (-kv[1], kv[0]))
    rates = [(errors_per_minute[mi] / n, mi) for mi, n in per_minute.items() if n >= MIN_REQUESTS]
    rate, worst = min(rates, key=lambda r: (-r[0], r[1]))     # highest rate; earliest minute on a tie
    return {
        "lines": lines, "parsed": lines - malformed, "malformed": malformed,
        "top_ips": top(ips), "top_5xx_paths": top(paths_5xx),
        "minutes": len(per_minute),
        "requests_per_minute_mean": round((lines - malformed) / len(per_minute), 1),
        "busiest_minute": [busiest[0], busiest[1]],
        "worst_error_minute": {"minute": worst, "requests": per_minute[worst],
                               "errors_5xx": errors_per_minute[worst], "error_rate": round(rate, 3)},
    }


def app_report(path: str) -> dict:
    lines = malformed = 0
    errors_by_path = Counter()
    latency = defaultdict(list)
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            lines += 1
            try:
                rec = json.loads(line)
                key = f'{rec["method"]} {rec["path"]}'
                ms = int(rec["latency_ms"])
            except (json.JSONDecodeError, KeyError, TypeError, ValueError):
                malformed += 1
                continue
            latency[key].append(ms)
            if rec.get("level") == "ERROR":
                errors_by_path[key] += 1
    avg = {k: sum(v) / len(v) for k, v in latency.items()}
    slowest = max(avg, key=lambda k: (avg[k], k))
    return {
        "lines": lines, "parsed": lines - malformed, "malformed": malformed,
        "errors_by_endpoint": dict(sorted(errors_by_path.items())),
        "slowest_endpoint": [slowest, round(avg[slowest], 1)],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Brewbase traffic and error report")
    parser.add_argument("access_log")
    parser.add_argument("app_log")
    parser.add_argument("-o", "--output", default="report.json")
    args = parser.parse_args()
    report = {"access": access_report(args.access_log), "app": app_report(args.app_log)}
    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
        f.write("\n")
    a = report["access"]
    print(f"access: {a['parsed']:,} requests parsed, {a['malformed']} malformed lines")
    print("top client IPs:", ", ".join(f"{ip} ({n:,})" for ip, n in a["top_ips"]))
    print("top 5xx paths: ", ", ".join(f"{p} ({n})" for p, n in a["top_5xx_paths"]))
    print(f"busiest minute: {a['busiest_minute'][0]} ({a['busiest_minute'][1]} requests)")
    w = a["worst_error_minute"]
    print(f"worst error minute: {w['minute']} ({w['errors_5xx']}/{w['requests']} = {w['error_rate']:.1%})")
    print(f"app: {report['app']['parsed']:,} records, {report['app']['malformed']} malformed;"
          f" slowest endpoint {report['app']['slowest_endpoint'][0]}")
    print(f"wrote {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
chmod +x "$work/traffic_report.py"
echo "Wrote $work/traffic_report.py"
