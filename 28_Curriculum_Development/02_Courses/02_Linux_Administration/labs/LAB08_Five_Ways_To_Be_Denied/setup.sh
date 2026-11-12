#!/usr/bin/env bash
# C02-LAB08 setup: build five small Brewbase access scenarios, then break each one. Ubuntu 24.04 or Rocky Linux 9
# with systemd. Fault 4 (SELinux label) is applied only where SELinux is enforcing (rocky1).
# Needs root: re-runs itself with sudo. Safe to run again (it rebuilds everything, then breaks it again).
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab08
libexec=/usr/local/libexec/c02-lab08
mkdir -p "$state" "$libexec"
touch "$state/created"
record() { grep -qx "$1" "$state/created" || echo "$1" >> "$state/created"; }
selinux_enforcing() { command -v getenforce >/dev/null && [[ $(getenforce) == Enforcing ]]; }

echo "== accounts"
for u in asha ravi; do
  if ! id "$u" >/dev/null 2>&1; then useradd -m -s /bin/bash "$u"; record "user:$u"; fi
done
if ! id brewbase >/dev/null 2>&1; then useradd -r -s /usr/sbin/nologin brewbase; record user:brewbase; fi
if ! getent group reports >/dev/null; then groupadd reports; record group:reports; fi
install -m 0755 "$here/files/ravi-report.sh" "$libexec/ravi-report.sh"
install -m 0755 "$here/files/reporter.sh" "$libexec/reporter.sh"
install -m 0755 "$here/files/c02-lab08-deploy.sh" /usr/local/sbin/c02-lab08-deploy

echo "== fault 1: the menu (a parent directory without x)"
install -d -o root -g root -m 0755 /srv/brewbase-menu /srv/brewbase-menu/today
printf 'espresso,2.40\nflat white,3.10\noat latte,3.40\n' > /srv/brewbase-menu/today/menu.csv
chmod 0644 /srv/brewbase-menu/today/menu.csv
chmod 0700 /srv/brewbase-menu                                  # the fault

echo "== fault 2: Ravi's report job (group membership not active in a running process)"
install -d -o root -g reports -m 0750 /srv/brewbase-sales
printf 'date,orders,revenue\n2026-11-11,412,1388.60\n' > /srv/brewbase-sales/daily.csv
chown root:reports /srv/brewbase-sales/daily.csv
chmod 0640 /srv/brewbase-sales/daily.csv
gpasswd -d ravi reports >/dev/null 2>&1 || true
cat > /etc/systemd/system/c02-lab08-ravi-report.service <<EOF
[Unit]
Description=C02-LAB08 Ravi's report job (stands in for a job in his login session)

[Service]
User=ravi
ExecStart=/bin/bash $libexec/ravi-report.sh
Restart=on-failure
EOF
systemctl daemon-reload
systemctl restart c02-lab08-ravi-report.service
sleep 2
usermod -aG reports ravi                                       # the fault: added after the job started

echo "== fault 3: brewbase-reporter (service log directory owned by root)"
rm -rf /var/log/brewbase-reporter
install -d -o root -g root -m 0755 /var/log/brewbase-reporter   # the fault
cat > /etc/systemd/system/brewbase-reporter.service <<EOF
[Unit]
Description=C02-LAB08 brewbase-reporter (writes a report line every 5 seconds)

[Service]
User=brewbase
Group=brewbase
ExecStart=/bin/bash $libexec/reporter.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl reset-failed brewbase-reporter.service 2>/dev/null || true
systemctl enable brewbase-reporter.service >/dev/null 2>&1
systemctl restart brewbase-reporter.service || true

echo "== fault 5: orders.env (immutable attribute)"
mkdir -p /etc/brewbase-lab08
[[ -f /etc/brewbase-lab08/orders.env ]] && chattr -i /etc/brewbase-lab08/orders.env
printf '# Brewbase orders settings (C02-LAB08)\nORDERS_BIND=127.0.0.1\nORDERS_PORT=8000\nORDERS_LOG_LEVEL=info\n' \
  > /etc/brewbase-lab08/orders.env
chmod 0644 /etc/brewbase-lab08/orders.env
chattr +i /etc/brewbase-lab08/orders.env                       # the fault

if selinux_enforcing; then
  echo "== fault 4: the Brewbase web page on rocky1 (wrong SELinux label)"
  if ! rpm -q nginx >/dev/null 2>&1; then dnf install -y -q nginx; record pkg:nginx; fi
  systemctl enable --now nginx >/dev/null 2>&1
  rm -rf /usr/share/nginx/html/brewbase /root/c02-lab08-site
  mkdir -p /root/c02-lab08-site
  printf '<!doctype html><title>Brewbase</title><h1>Brewbase menu</h1>\n' > /root/c02-lab08-site/index.html
  chmod 0755 /root/c02-lab08-site && chmod 0644 /root/c02-lab08-site/index.html
  mv /root/c02-lab08-site /usr/share/nginx/html/brewbase          # the fault: mv keeps admin_home_t
  echo selinux > "$state/fault4"
else
  echo "== fault 4 skipped: SELinux is not enforcing here (it applies to rocky1)"
  rm -f "$state/fault4"
fi

cat <<'EOF'

=== Five messages in the ops channel ===============================================================
1. asha:  "cat /srv/brewbase-menu/today/menu.csv says Permission denied, but the deploy notes say
           the menu is readable by everyone."
2. ravi:  "I was added to the reports group this morning. My report job (c02-lab08-ravi-report)
           still logs DENIED for /srv/brewbase-sales/daily.csv."
3. alert: "brewbase-reporter.service keeps restarting; no new lines in its log since the restore."
4. web:   (rocky1 only) "http://127.0.0.1/brewbase/ returns 403 Forbidden since we moved the new page in."
5. deploy:"sudo c02-lab08-deploy fails with 'Operation not permitted', even with sudo."
=====================================================================================================
Fix each with the narrowest change, verify as the affected identity, write an incident note each.
Then run: sudo bash check.sh
EOF
