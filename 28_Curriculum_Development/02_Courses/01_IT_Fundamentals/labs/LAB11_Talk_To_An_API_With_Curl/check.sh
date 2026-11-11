#!/usr/bin/env bash
# C01-LAB11 check: validate ~/c01-lab11/requests.txt by replaying every local request it records.
#   bash check.sh            check your work
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. Ubuntu 24.04, no sudo needed.
set -euo pipefail

work="$HOME/c01-lab11"

if [[ ${1:-} == --cleaned ]]; then
  fail=0
  if [[ -e "$work" ]]; then echo "FAIL $work still exists"; fail=1; else echo "PASS $work has been removed"; fi
  for port in 8000 8080; do
    if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
      echo "FAIL something still listens on 127.0.0.1:$port"; fail=1
    else
      echo "PASS nothing listens on 127.0.0.1:$port"
    fi
  done
  exit "$fail"
fi

python3 - "$work/requests.txt" <<'PY'
import http.client
import sys
import urllib.parse

path = sys.argv[1]
fails = 0


def result(ok, message):
    global fails
    print(("PASS " if ok else "FAIL ") + message)
    if not ok:
        fails += 1


try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    print(f"FAIL {path} not found: run setup.sh, then record your requests in that file")
    sys.exit(1)

rows = []
for number, line in enumerate(lines, 1):
    if not line.strip() or line.lstrip().startswith("#"):
        continue
    fields = [f.strip() for f in line.split("|")]
    if len(fields) != 6:
        result(False, f"line {number}: expected 6 fields separated by |, found {len(fields)}")
        continue
    rows.append([number] + fields)

result(len(rows) >= 5, f"{len(rows)} request row(s) recorded (at least 5 needed)")
recorded = {row[4] for row in rows}
for code in ("200", "404", "405"):
    result(code in recorded, f"a {code} response is recorded")
result(any(row[1].upper() == "POST" for row in rows), "at least one POST request is recorded")
result(any(":8000/" in row[2] for row in rows), "at least one request to the static JSON server on port 8000")
result(any(":8080/" in row[2] for row in rows), "at least one request to brewbase-mini on port 8080")

for number, method, url, data, status, field, value in rows:
    parts = urllib.parse.urlsplit(url)
    if parts.hostname not in ("127.0.0.1", "localhost"):
        print(f"INFO line {number}: {url} is not a local URL, so it is not replayed")
        continue
    if field in ("", "-") or value in ("", "-"):
        result(False, f"line {number}: FIELD and VALUE must both be filled in")
        continue
    body = None if data in ("", "-") else data.encode("utf-8")
    headers = {"Content-Type": "application/json"} if body else {}
    target = (parts.path or "/") + (f"?{parts.query}" if parts.query else "")
    try:
        conn = http.client.HTTPConnection(parts.hostname, parts.port or 80, timeout=5)
        conn.request(method.upper(), target, body=body, headers=headers)
        resp = conn.getresponse()
        text = "\n".join(f"{k}: {v}" for k, v in resp.getheaders()) + "\n" + resp.read().decode("utf-8", "replace")
        conn.close()
    except OSError as err:
        result(False, f"line {number}: {method} {url} could not be sent ({err}); is setup.sh's server running?")
        continue
    result(str(resp.status) == status, f"line {number}: {method} {url} returns {resp.status} (you recorded {status})")
    result(value in text, f"line {number}: the value '{value}' you read for '{field}' appears in the response")

print("All checks passed." if not fails else f"{fails} check(s) failed.")
sys.exit(1 if fails else 0)
PY
