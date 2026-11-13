#!/usr/bin/env bash
# Build and run the orders-api stand-in as a container, measure start time and memory, append a row to the CSV.
# Needs Docker (or a Docker-compatible CLI). Usage: bash measure_container.sh OUT_CSV
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:?usage: measure_container.sh OUT_CSV}"
PORT="${CPORT:-3001}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "" >/dev/null 2>&1 || PYTHON=python
command -v docker >/dev/null 2>&1 || { echo "docker not found: skip the container measurement" >&2; exit 3; }
docker build -q -t c16-lab06-orders-api "$HERE" >/dev/null
docker rm -f c16-lab06-api >/dev/null 2>&1 || true
t0=$("$PYTHON" -c "import time;print(time.time())")
docker run -d --name c16-lab06-api -p "127.0.0.1:$PORT:3000" c16-lab06-orders-api >/dev/null
START=$("$PYTHON" - "$PORT" "$t0" <<'PY'
import sys, time, urllib.request
port, t0 = sys.argv[1], float(sys.argv[2])
while time.time() - t0 < 60:
    try:
        if urllib.request.urlopen(f"http://127.0.0.1:{port}/readyz", timeout=1).status == 200:
            break
    except Exception:
        time.sleep(0.05)
else:
    sys.exit("not ready in 60 s")
t1 = time.time()
for _ in range(20):
    urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=2).read()
print(round(t1 - t0, 2))
PY
) || { docker rm -f c16-lab06-api >/dev/null; echo "FAIL container did not become ready" >&2; exit 1; }
MEM=$(docker stats --no-stream --format '{{.MemUsage}}' c16-lab06-api | awk '{print $1}')
# MemUsage looks like 18.4MiB / 7.6GiB; convert the first number to MB
MB=$("$PYTHON" - "$MEM" <<'PY'
import re, sys
m = re.match(r"([\d.]+)([KMG])i?B", sys.argv[1])
v = float(m.group(1)); u = m.group(2)
print(round(v / 1024 if u == "K" else v * 1024 if u == "G" else v, 1))
PY
)
docker rm -f c16-lab06-api >/dev/null
"$PYTHON" "$HERE/measure.py" record container "$START" "$MB" "$OUT"
