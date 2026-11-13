#!/usr/bin/env bash
# C16-LAB11 check: PASS/FAIL lines; exits non-zero on any failure. Fails right after setup.sh, passes after the faults are fixed.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab11}"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
rc=0
before=$(wc -l < "$NL_RUN/db/orders.log" 2>/dev/null || echo 0)
if out=$(sudo ip netns exec c16-app python3 "$LAB_DIR/files/orders_api.py" --count 5 2>&1); then
  echo "PASS orders-api wrote 5 orders ($out)"
else
  echo "FAIL orders-api could not write: $out"; rc=1
fi
after=$(wc -l < "$NL_RUN/db/orders.log" 2>/dev/null || echo 0)
if [ $((after - before)) -eq 5 ]; then echo "PASS 5 new rows in the database log"; else echo "FAIL expected 5 new rows, saw $((after - before))"; rc=1; fi
if sudo ip netns exec c16-app ip route | grep -q '^default via 10.10.2.1'; then echo "PASS app subnet has its default route"; else echo "FAIL app subnet has no default route"; rc=1; fi
if sudo ip netns exec c16-db ss -ltn | grep -q '10.10.3.10:5432\|0.0.0.0:5432'; then echo "PASS database listens on its subnet address"; else echo "FAIL database does not listen on 10.10.3.10:5432"; rc=1; fi
if sudo ip netns exec c16-app timeout 3 python3 -c "import socket;socket.create_connection(('10.10.1.10',8080),2)" 2>/dev/null; then echo "FAIL app can start connections to web:8080 (rules too open)"; rc=1; else echo "PASS app still cannot reach web (least exposure kept)"; fi
if [ -f "$LAB_DIR/incident-note.md" ]; then
  for h in Symptom Cause Fix Prevention; do
    if grep -qi "^## *$h" "$LAB_DIR/incident-note.md"; then echo "PASS incident note has a '$h' section"; else echo "FAIL incident note lacks a '## $h' section"; rc=1; fi
  done
else echo "FAIL incident-note.md not written yet"; rc=1; fi
exit $rc
