#!/usr/bin/env bash
# C16-LAB15 setup: starts a TLS-only database stand-in and an object-store stand-in on 127.0.0.1 and writes a BROKEN config.
# Needs Python 3.9+ and openssl. No cloud account, no real secrets (all values are lab-only).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab15}"
PY=python3; python3 -c "import sys" >/dev/null 2>&1 || PY=python
command -v openssl >/dev/null 2>&1 || { echo "openssl is required"; exit 1; }
bash "$HERE/cleanup.sh" --quiet >/dev/null 2>&1 || true
mkdir -p "$LAB_DIR/run"
cp "$HERE"/files/*.py "$LAB_DIR/"
export MSYS_NO_PATHCONV=1
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$LAB_DIR/run/key.pem" -out "$LAB_DIR/run/cert.pem" -days 2 -subj "/CN=localhost" >/dev/null 2>&1
cat > "$LAB_DIR/config.env" <<'C'
# Brewbase orders-api and worker settings (lab-only values)
DB_HOST=127.0.0.1
DB_PORT=54320
DB_USER=orders
DB_PASSWORD=lab-only-password
DB_SSLMODE=disable
FAIL_DB_POOL_SIZE=1
POOL_TIMEOUT_S=2
STORE_URL=http://127.0.0.1:9100/receipts-bucket
STORE_KEY=worker-key-1
C
cat > "$LAB_DIR/policy.json" <<'P'
{"rules": [
  {"principal": "worker", "actions": ["get"], "prefix": ""},
  {"principal": "admin",  "actions": ["get", "put"], "prefix": ""}
]}
P
cd "$LAB_DIR"
nohup "$PY" minidb.py --cert run/cert.pem --key run/key.pem --require-tls --max-conn 20 > run/db.log 2>&1 &
echo $! > run/db.pid
nohup "$PY" minis3.py --policy policy.json > run/store.log 2>&1 &
echo $! > run/store.pid
for _ in $(seq 1 30); do
  if (exec 3<>/dev/tcp/127.0.0.1/54320) 2>/dev/null && (exec 3<>/dev/tcp/127.0.0.1/9100) 2>/dev/null; then break; fi
  sleep 0.3
done
echo "Environment ready in $LAB_DIR (logs: run/db.log, run/store.log)."
echo "Symptom: orders stay PENDING and menu images return 403."
echo "Try:     cd $LAB_DIR && $PY brewapp.py --config config.env --orders 50"
