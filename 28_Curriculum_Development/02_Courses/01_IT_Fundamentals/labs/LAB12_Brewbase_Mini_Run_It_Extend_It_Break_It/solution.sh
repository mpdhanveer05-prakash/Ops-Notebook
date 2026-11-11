#!/usr/bin/env bash
# C01-LAB12 reference solution: the /hours extension (Part C) and the three fixes (Part D),
# done the way the README describes, as a script. Ubuntu 24.04, no sudo needed. Run setup.sh first.
set -euo pipefail

work="$HOME/brewbase-mini"
[[ -f "$work/brewbase_mini.py" ]] || { echo "ERROR: $work not found; run setup.sh first" >&2; exit 1; }
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
pids_on() { ss -ltnpH "sport = :$1" | grep -o 'pid=[0-9]*' | cut -d= -f2 | sort -u; }

echo "== Evidence: who listens on 8080 and 8081?"
ss -ltnp | grep -E ':808[01] ' || true

echo "== Fix 1: stop the forgotten test site that owns port 8080"
for pid in $(pids_on 8080); do ps -o pid=,args= -p "$pid"; kill "$pid"; done

echo "== Stop the misconfigured brewbase-mini on 8081"
for pid in $(pids_on 8081); do ps -o pid=,args= -p "$pid"; kill "$pid"; done
for _ in $(seq 50); do { port_open 8080 || port_open 8081; } || break; sleep 0.1; done

echo "== Fixes 2 and 3: listen on all addresses, on the forwarded port 8080"
sed -i -e 's/^BREWBASE_HOST=.*/BREWBASE_HOST=0.0.0.0/' -e 's/^BREWBASE_PORT=.*/BREWBASE_PORT=8080/' "$work/brewbase.env"
cat "$work/brewbase.env"

echo "== Part C: add GET /hours by copying the /menu pattern (skipped if already there)"
python3 - "$work/brewbase_mini.py" <<'PY'
import sys
path = sys.argv[1]
src = open(path, encoding="utf-8").read()
if '"/hours"' in src:
    print("/hours already present")
else:
    src = src.replace("ORDERS = []\n",
                      'ORDERS = []\nHOURS = {"Mon-Fri": "07:00-18:00", "Sat-Sun": "08:00-16:00"}\n', 1)
    src = src.replace("            self.respond(200, MENU)\n",
                      "            self.respond(200, MENU)\n"
                      '        elif self.path == "/hours":\n'
                      "            self.respond(200, HOURS)\n", 1)
    open(path, "w", encoding="utf-8").write(src)
    print("added /hours")
PY
python3 -m py_compile "$work/brewbase_mini.py"

echo "== Restart brewbase-mini with the corrected settings"
nohup "$work/start-server.sh" >"$work/server.log" 2>&1 </dev/null &
for _ in $(seq 50); do port_open 8080 && break; sleep 0.1; done
ss -ltn | grep -E ':808[01] ' || true

echo "== Verify from the client side"
python3 "$work/brewbase_client.py" menu
curl -s http://127.0.0.1:8080/hours 2>/dev/null || python3 -c 'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8080/hours").read().decode())'
echo
