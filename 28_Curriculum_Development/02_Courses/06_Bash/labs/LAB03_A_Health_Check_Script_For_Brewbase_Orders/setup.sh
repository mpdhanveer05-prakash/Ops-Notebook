#!/usr/bin/env bash
# C06-LAB03 setup: install ShellCheck and curl, install the orders test stub as the systemd unit
# c06-lab03-orders (127.0.0.1:13080), and create ~/c06-lab03 with a starter check-orders.sh.
# The stub is separate from C02's brewbase-orders, so the lab never touches your real service.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab03"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

echo "== 1/3 packages"
missing=()
for t in shellcheck curl python3 ss; do command -v "$t" >/dev/null || missing+=("$t"); done
if ((${#missing[@]})); then
  as_root apt-get update -qq
  as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq shellcheck curl python3 iproute2
fi

echo "== 2/3 stub unit c06-lab03-orders"
as_root install -d -m 0755 /usr/local/lib/c06-lab03 /var/lib/c06-lab03
as_root install -m 0644 "$here/files/orders_stub.py" /usr/local/lib/c06-lab03/orders_stub.py
as_root install -m 0644 "$here/files/c06-lab03-orders.service" /etc/systemd/system/c06-lab03-orders.service
echo ok | as_root tee /var/lib/c06-lab03/mode >/dev/null
as_root chmod 0644 /var/lib/c06-lab03/mode
as_root systemctl daemon-reload
as_root systemctl restart c06-lab03-orders
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -s -o /dev/null --max-time 1 http://127.0.0.1:13080/healthz && break
  sleep 0.5
done
systemctl --no-pager --lines=0 status c06-lab03-orders | head -n 3

echo "== 3/3 work folder $work"
mkdir -p "$work"
if [[ ! -f $work/check-orders.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# check-orders.sh - health check for brewbase-orders (C06-LAB03)' '' >"$work/check-orders.sh"
  chmod +x "$work/check-orders.sh"
fi
cat <<EOF

Write $work/check-orders.sh (README, "The specification"). Try it against the stub:
  ORDERS_UNIT=c06-lab03-orders ORDERS_PORT=13080 ~/c06-lab03/check-orders.sh; echo \$?
Change the stub's behaviour with:  echo slow | sudo tee /var/lib/c06-lab03/mode   (ok | slow | error)
Then run: bash check.sh
EOF
