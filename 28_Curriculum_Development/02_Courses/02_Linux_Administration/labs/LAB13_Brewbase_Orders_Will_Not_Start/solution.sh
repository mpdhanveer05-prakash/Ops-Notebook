#!/usr/bin/env bash
# C02-LAB13 reference solution: the service-diagnosis routine from C02-L13 as a script. It prints the evidence
# at each step, fixes only what the evidence shows, and handles any combination of the six faults.
# Ubuntu 24.04 or Rocky Linux 9. Needs root: re-runs itself with sudo. Run setup.sh first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

svc=brewbase-orders.service
unit=/etc/systemd/system/$svc
dropdir=/etc/systemd/system/$svc.d
envf=/etc/brewbase/orders.env
logdir=/var/log/brewbase
health() { curl -fsS --max-time 2 http://127.0.0.1:3000/healthz; }

echo "== 0. Symptom"
health || echo "health check: no answer"

echo "== 1. Status: does the unit load, what is its state and last result?"
systemctl --no-pager status "$svc" 2>&1 | head -n 8 || true
systemctl show "$svc" -p LoadState -p ActiveState -p Result -p ExecMainStatus

echo "== 2. Unit syntax (systemd-analyze verify)"
systemd-analyze verify "$unit" 2>&1 | grep -v '^$' || true
if [[ $(systemctl show "$svc" -P LoadState) != loaded ]]; then
  for f in "$dropdir"/*.conf; do
    if grep -q '^ExecStart=.' "$f"; then
      echo "evidence: $f adds a second ExecStart= (only Type=oneshot may have several)."
      echo "fix: remove the leftover debugging drop-in $f"
      rm -f "$f"
    fi
  done
  systemctl daemon-reload
fi

echo "== 3. Journal for this unit, this boot"
journalctl -u "$svc" -b --no-pager -n 15 || true

echo "== 4. Configuration the unit points at"
exe=$(systemctl show "$svc" -P ExecStart | sed -n 's/.*path=\([^ ;]*\).*/\1/p' | head -n1)
echo "ExecStart program: ${exe:-?}"
if [[ -n $exe && ! -x $exe ]]; then
  echo "evidence: $exe does not exist (status 203/EXEC). fix: use $(command -v python3)"
  sed -i "s#^ExecStart=$exe #ExecStart=$(command -v python3) #" "$unit"
  systemctl daemon-reload
fi
if [[ ! -f $envf ]]; then
  echo "evidence: EnvironmentFile $envf is missing (Result: resources)"
  if [[ -f $envf.old ]]; then
    echo "fix: rename $envf.old back to $envf"
    mv "$envf.old" "$envf"
  fi
fi
if grep -nE '^[A-Z_]+=.*[[:space:]]#' "$envf"; then
  echo "evidence: a '#' comment after a value becomes part of the value in an EnvironmentFile"
  echo "fix: move the comment to its own line"
  sed -i -E 's/^([A-Z_]+=[^#]*[^[:space:]#])[[:space:]]+#[[:space:]]*(.*)$/# \2\n\1/' "$envf"
fi
cat "$envf"

echo "== 5. Reproduce by hand as the service user, with the service's settings (3-second run)"
set -a; . "$envf"; set +a
ORDERS_PORT=$(systemctl show "$svc" -P Environment | tr ' ' '\n' | sed -n 's/^ORDERS_PORT=//p')
export ORDERS_PORT
runuser -u brewbase -- timeout 3 python3 /opt/brewbase/orders_api.py 2>&1 | head -n 3 || true
if ! runuser -u brewbase -- test -w "$logdir"; then
  echo "evidence: user brewbase cannot write $logdir ($(stat -c '%U:%G %a' "$logdir"))"
  echo "fix: give the directory back to the service account (not chmod 777, not User=root)"
  chown brewbase:brewbase "$logdir"
  chmod 0750 "$logdir"
fi

echo "== 6. Dependencies: is port ${ORDERS_PORT:-3000} free?"
ss -ltnp "sport = :${ORDERS_PORT:-3000}"
holder=$(ss -ltnpH "sport = :${ORDERS_PORT:-3000}" | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -n1)
if [[ -n $holder ]]; then
  owner_unit=$(sed -n 's#^0::.*/\([^/]*\.service\)$#\1#p' "/proc/$holder/cgroup")
  echo "PID $holder belongs to unit: ${owner_unit:-unknown}"
  if [[ -n $owner_unit && $owner_unit != "$svc" ]]; then
    echo "evidence: $owner_unit holds the port the service needs. fix: stop that unit"
    systemctl stop "$owner_unit"
  fi
fi

echo "== 7. Apply: clear the failed state and start once, after all fixes"
systemctl reset-failed "$svc"
systemctl restart "$svc"
for _ in $(seq 50); do health >/dev/null 2>&1 && break; sleep 0.2; done

echo "== 8. Verify as the client and from systemd's side"
health
systemctl --no-pager status "$svc" | head -n 5
