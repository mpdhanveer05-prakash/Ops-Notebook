#!/usr/bin/env bash
# C16-LAB05 check: PASS/FAIL lines, non-zero exit on any failure. Add LIVE=1 VM_IP=ADDRESS to test a running VM too.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab05}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "import yaml" >/dev/null 2>&1 || PYTHON=python
rc=0
if ! "$PYTHON" "$LAB_DIR/validate_userdata.py" "$LAB_DIR/user-data.yaml" "$LAB_DIR/id_lab.pub"; then rc=1; fi
# mock metadata: plain GET refused, token flow works
PORT="${MOCK_PORT:-8169}"
"$PYTHON" "$LAB_DIR/mock_imds.py" "$PORT" >/dev/null 2>&1 &
MP=$!
trap 'kill $MP 2>/dev/null || true' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null --max-time 1 "http://127.0.0.1:$PORT/" && break; sleep 0.3; done
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://127.0.0.1:$PORT/latest/meta-data/instance-id")
if [ "$code" = 401 ]; then echo "PASS mock metadata refuses a plain GET (401)"; else echo "FAIL mock metadata answered $code to a plain GET"; rc=1; fi
TOKEN=$(curl -s --max-time 3 -X PUT "http://127.0.0.1:$PORT/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
got=$(curl -s --max-time 3 -H "X-aws-ec2-metadata-token: $TOKEN" "http://127.0.0.1:$PORT/latest/meta-data/instance-id")
if [ "$got" = "i-0mockmockmock0001" ]; then echo "PASS token flow returns the instance id"; else echo "FAIL token flow returned '$got'"; rc=1; fi
if [ -f "$LAB_DIR/notes.md" ]; then
  for h in Sizing Billing Metadata; do
    if grep -qi "^## *$h" "$LAB_DIR/notes.md"; then echo "PASS notes.md has a '$h' section"; else echo "FAIL notes.md lacks a '## $h' section"; rc=1; fi
  done
else
  echo "FAIL notes.md not written yet"; rc=1
fi
if [ "${LIVE:-0}" = "1" ]; then
  if curl -fsS --max-time 10 "http://${VM_IP:?set VM_IP}/" | grep -q Brewbase; then echo "PASS live VM serves the Brewbase page"; else echo "FAIL live VM did not return the Brewbase page"; rc=1; fi
fi
exit $rc
