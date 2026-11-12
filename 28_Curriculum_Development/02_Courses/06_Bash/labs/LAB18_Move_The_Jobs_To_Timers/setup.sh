#!/usr/bin/env bash
# C06-LAB18 setup: recreate the end state of C06-LAB17 if it is not there - the reference brewbase-ops
# scripts in /opt/brewbase-ops, sample logs for today and yesterday, a brewbase-orders service on
# 127.0.0.1:3000 and the two cron jobs in /etc/cron.d/brewbase-ops - and create the brewops account.
#   sudo bash setup.sh
# Records what it created in /var/lib/c06-lab18 so cleanup.sh removes only that.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
state=/var/lib/c06-lab18
mkdir -p "$state"

# 1. Packages: cron, curl, python3, logger.
need=()
command -v cron >/dev/null 2>&1 || command -v crond >/dev/null 2>&1 || need+=(cron)
command -v curl >/dev/null 2>&1 || need+=(curl)
command -v python3 >/dev/null 2>&1 || need+=(python3)
command -v logger >/dev/null 2>&1 || need+=(bsdutils)
if ((${#need[@]})); then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq "${need[@]}" >/dev/null
fi
cron_unit=cron
[[ -e /usr/lib/systemd/system/crond.service ]] && cron_unit=crond
systemctl enable --now "$cron_unit" >/dev/null 2>&1 || true

# 2. The brewbase service account (reused if C02-LAB06 or C02-LAB11 created it).
if ! id brewbase >/dev/null 2>&1; then
  useradd --system --shell /usr/sbin/nologin --home-dir /nonexistent --no-create-home brewbase
  touch "$state/created-user"
fi

# 3. The toolkit.
[[ -e /opt/brewbase-ops ]] || touch "$state/created-opt"
install -d -m 755 /opt/brewbase-ops/bin /opt/brewbase-ops/lib /opt/brewbase-ops/stub
install -m 755 "$here"/files/brewbase-ops/bin/* /opt/brewbase-ops/bin/
install -m 644 "$here"/files/brewbase-ops/lib/common.sh /opt/brewbase-ops/lib/
install -m 644 "$here"/files/brewbase-ops/stub/orders_stub.py /opt/brewbase-ops/stub/

# 4. Sample logs: lines for yesterday and today, readable by the brewbase group.
if [[ ! -d /var/log/brewbase ]]; then
  install -d -o brewbase -g brewbase -m 750 /var/log/brewbase
  touch "$state/created-logdir"
fi
y=$(date -d yesterday +%F)
t=$(date +%F)
cat >/var/log/brewbase/lab18-sample.log <<EOF
${y}T06:15:02Z ERROR orders-api database connection refused
${y}T06:15:09Z WARN orders-api retrying db in 5s
${y}T06:15:20Z INFO orders-api database connection restored
${y}T09:00:00Z INFO menu-api GET /api/menu 200 12ms
${y}T13:40:11Z ERROR menu-api template special-of-the-day missing
${t}T00:05:00Z INFO orders-api nightly cache refresh done
EOF
chown root:brewbase /var/log/brewbase/lab18-sample.log
chmod 640 /var/log/brewbase/lab18-sample.log

# 5. Something for check-orders to check.
health() { curl -s -o /dev/null -w '%{http_code}' --max-time 2 http://127.0.0.1:3000/healthz 2>/dev/null || true; }
if ! systemctl is-active --quiet brewbase-orders; then
  if systemctl cat brewbase-orders >/dev/null 2>&1; then
    systemctl start brewbase-orders || true
  else
    systemd-run --quiet --unit=brewbase-orders --uid=brewbase --setenv=ORDERS_PORT=3000 \
      /usr/bin/python3 /opt/brewbase-ops/stub/orders_stub.py
    touch "$state/started-stub"
  fi
fi
for _ in $(seq 1 20); do
  [[ $(health) == 200 ]] && break
  sleep 0.5
done

# 6. The starting point: the C06-LAB17 cron file (kept if you have your own).
if [[ ! -e /etc/cron.d/brewbase-ops ]]; then
  install -m 644 -o root -g root /dev/stdin /etc/cron.d/brewbase-ops <<'TAB'
# brewbase-ops scheduled jobs (state at the end of C06-LAB17)
SHELL=/bin/bash
PATH=/opt/brewbase-ops/bin:/usr/bin:/bin
MAILTO=""
*/5 * * * * brewbase check-orders 2>&1 | logger -t bb-health
30  2 * * * brewbase bb-nightly-summary 2>&1 | logger -t bb-nightly
TAB
fi

# 7. brewops: an ordinary account for the weekly user timer, allowed to read the Brewbase logs.
if ! id brewops >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash brewops
  touch "$state/created-brewops"
fi
usermod -aG brewbase brewops

echo "setup: ready."
echo "  cron service:   $cron_unit ($(systemctl is-active "$cron_unit" || true))"
echo "  toolkit:        /opt/brewbase-ops/bin: $(cd /opt/brewbase-ops/bin && echo *)"
echo "  sample log:     /var/log/brewbase/lab18-sample.log (dates $y and $t)"
echo "  cron jobs:      $(grep -c ' brewbase ' /etc/cron.d/brewbase-ops) in /etc/cron.d/brewbase-ops (to be converted)"
echo "  user account:   $(id brewops)"
echo "  orders health:  $(/opt/brewbase-ops/bin/check-orders || true)"
