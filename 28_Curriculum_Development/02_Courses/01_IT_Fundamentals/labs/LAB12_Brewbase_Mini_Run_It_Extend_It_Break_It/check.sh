#!/usr/bin/env bash
# C01-LAB12 check: is brewbase-mini healthy again, extended with /hours, and reachable from outside the VM?
#   bash check.sh            check your work (run it inside the VM)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. Ubuntu 24.04, no sudo needed.
# It cannot see your host computer: confirm the host browser step yourself (README, Validation).
set -euo pipefail

work="$HOME/brewbase-mini"
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

if [[ ${1:-} == --cleaned ]]; then
  fail=0
  if [[ -e "$work" ]]; then echo "FAIL $work still exists"; fail=1; else echo "PASS $work has been removed"; fi
  for port in 8080 8081; do
    if port_open "$port"; then echo "FAIL something still listens on port $port"; fail=1
    else echo "PASS nothing listens on port $port"; fi
  done
  exit "$fail"
fi

# The VM's own non-loopback IPv4 address: what the hypervisor forwards to.
vm_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
if [[ -z "$vm_ip" ]]; then
  vm_ip=$(ip -4 -o addr show scope global 2>/dev/null | awk '{sub(/\/.*/, "", $4); print $4; exit}')
fi

python3 - "$work" "${vm_ip:-}" <<'PY'
import json
import os
import sys
import urllib.error
import urllib.request

work, vm_ip = sys.argv[1], sys.argv[2]
fails = 0


def result(ok, message):
    global fails
    print(("PASS " if ok else "FAIL ") + message)
    if not ok:
        fails += 1


def get(url):
    """Return (status, parsed JSON or None, server header) or raise OSError."""
    try:
        with urllib.request.urlopen(url, timeout=3) as r:
            status, raw, server = r.status, r.read(), r.headers.get("Server", "")
    except urllib.error.HTTPError as err:
        status, raw, server = err.code, err.read(), err.headers.get("Server", "")
    try:
        return status, json.loads(raw), server
    except ValueError:
        return status, None, server


result(os.path.isfile(os.path.join(work, "brewbase_mini.py")), f"{work}/brewbase_mini.py exists")

settings = {}
env_file = os.path.join(work, "brewbase.env")
if os.path.isfile(env_file):
    for line in open(env_file, encoding="utf-8"):
        if "=" in line and not line.lstrip().startswith("#"):
            key, value = line.strip().split("=", 1)
            settings[key] = value.strip().strip('"').strip("'")
    result(settings.get("BREWBASE_PORT", "8080") == "8080",
           f"brewbase.env sets BREWBASE_PORT=8080 (found {settings.get('BREWBASE_PORT')!r})")
    result(settings.get("BREWBASE_HOST", "0.0.0.0") in ("0.0.0.0", ""),
           f"brewbase.env lets the server listen on all addresses (found BREWBASE_HOST={settings.get('BREWBASE_HOST')!r})")
else:
    result(False, f"{env_file} not found (run setup.sh first)")

try:
    status, body, server = get("http://127.0.0.1:8080/healthz")
    result(status == 200 and body == {"status": "ok"},
           f"port 8080 is answered by brewbase-mini (GET /healthz -> {status}, Server: {server})")
    status, body, _ = get("http://127.0.0.1:8080/menu")
    result(status == 200 and isinstance(body, list) and len(body) >= 3,
           f"GET /menu returns the menu as a JSON array ({status})")
    status, body, _ = get("http://127.0.0.1:8080/hours")
    result(status == 200 and body is not None, f"GET /hours returns JSON with status 200 (got {status})")
except OSError as err:
    result(False, f"nothing answers HTTP on 127.0.0.1:8080 ({getattr(err, 'reason', err)})")

if vm_ip:
    try:
        status, body, _ = get(f"http://{vm_ip}:8080/healthz")
        result(status == 200 and body == {"status": "ok"},
               f"brewbase-mini answers on the VM's network address {vm_ip}:8080, so the hypervisor can reach it")
    except OSError as err:
        result(False, f"brewbase-mini does not answer on {vm_ip}:8080 ({getattr(err, 'reason', err)}): "
                      "is it listening on 127.0.0.1 only?")
else:
    result(False, "the VM has no network address other than 127.0.0.1 (is its network connected?)")

try:
    get("http://127.0.0.1:8081/healthz")
    result(False, "something still listens on port 8081: stop the old misconfigured copy")
except OSError:
    result(True, "nothing is left listening on port 8081")

print("All checks passed. Now confirm the menu in your HOST browser (README, Validation)." if not fails
      else f"{fails} check(s) failed.")
sys.exit(1 if fails else 0)
PY
