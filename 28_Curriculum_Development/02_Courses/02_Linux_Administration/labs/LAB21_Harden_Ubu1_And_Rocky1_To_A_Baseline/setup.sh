#!/usr/bin/env bash
# C02-LAB21 setup: prepare the starting state and record a "before" Lynis audit.
#   bash setup.sh                         on ubu1 or rocky1, as your ops user (uses sudo)
#   LAB21_NET=192.168.57.0/24 bash setup.sh   if your host-only network is not 192.168.56.0/24
# It installs Lynis (from EPEL on Rocky) and a stand-in for an unused legacy service ("lab21-legacy-ftp", a small
# Python web server on port 2121) that the baseline says must be removed. It changes nothing else.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab21_common.sh
source "$here/files/lab21_common.sh"

echo "== 1/3 Lynis"
if ! command -v lynis >/dev/null; then
  [[ $FAMILY == rhel ]] && pkg_install epel-release
  pkg_install lynis
fi
lynis --version 2>/dev/null | head -n 1 || true

echo "== 2/3 a forgotten legacy service ($LEGACY_UNIT on port $LEGACY_PORT)"
as_root install -d -m 755 /srv/lab21-legacy
echo "old export files - nobody remembers who uses this" | as_root tee /srv/lab21-legacy/README.txt >/dev/null
as_root tee "/etc/systemd/system/$LEGACY_UNIT.service" >/dev/null <<UNIT
[Unit]
Description=Legacy file share (C02-LAB21 stand-in for an unused service)

[Service]
ExecStart=/usr/bin/python3 -m http.server $LEGACY_PORT --directory /srv/lab21-legacy
DynamicUser=yes

[Install]
WantedBy=multi-user.target
UNIT
as_root systemctl daemon-reload
as_root systemctl enable --now "$LEGACY_UNIT" >/dev/null 2>&1
sleep 1
as_root ss -tlnp | grep ":$LEGACY_PORT " || echo "(not listening yet)"

echo "== 3/3 the 'before' audit (takes a minute or two)"
lynis_run before

cat <<EOF

Starting state recorded in $WORK. Host-only network used for firewall rules: $NET
Now apply the 15-item baseline in README.md (or files/baseline.md), then run Lynis again:
  sudo lynis audit system --quick --no-colors > ~/lab21/lynis-after.txt; sudo cat /var/log/lynis-report.dat > ~/lab21/lynis-after.dat
and finally: bash check.sh
EOF
