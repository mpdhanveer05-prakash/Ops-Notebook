#!/usr/bin/env bash
# C16-LAB13 setup: create a virtual environment with moto (an S3 mock server) and boto3, then start moto on
# 127.0.0.1:5055 and the expiry gateway on 127.0.0.1:5056. Needs internet once, for pip.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB13_DIR:-$HOME/c16-lab13}
sys_py=${PYTHON:-python3}
command -v "$sys_py" >/dev/null 2>&1 || sys_py=python
mkdir -p "$base"
if [[ ! -d $base/.venv ]]; then
  "$sys_py" -m venv "$base/.venv"
  if [[ -x $base/.venv/bin/python ]]; then venv_py=$base/.venv/bin/python; else venv_py=$base/.venv/Scripts/python.exe; fi
  "$venv_py" -m pip install --quiet "moto[server]==5.2.5" "boto3==1.44.2"
fi
if [[ -x $base/.venv/bin/python ]]; then venv_py=$base/.venv/bin/python; else venv_py=$base/.venv/Scripts/python.exe; fi
cp "$here/files/s3_expiry_gateway.py" "$here/files/s3lab.py" "$base/"

alive() { [[ -f $1 ]] && kill -0 "$(cat "$1")" 2>/dev/null; }
cd "$base"
if ! alive moto.pid; then
  nohup "$venv_py" -m moto.server -H 127.0.0.1 -p 5055 > moto.log 2>&1 &
  echo $! > moto.pid
fi
if ! alive gateway.pid; then
  nohup "$venv_py" s3_expiry_gateway.py --listen 5056 --upstream 5055 > gateway.log 2>&1 &
  echo $! > gateway.pid
fi
# wait until the gateway answers (any HTTP status means it is up)
"$venv_py" - <<'PY'
import time, urllib.request, urllib.error
for _ in range(60):
    try:
        urllib.request.urlopen("http://127.0.0.1:5056/", timeout=2)
        break
    except urllib.error.HTTPError:
        break
    except Exception:
        time.sleep(0.5)
else:
    raise SystemExit("gateway did not start; see moto.log and gateway.log")
print("S3 mock ready: gateway http://127.0.0.1:5056 -> moto http://127.0.0.1:5055")
PY
echo "Work in $base. Dummy credentials: access key 'test', secret 'test'. Python with boto3: $venv_py"
