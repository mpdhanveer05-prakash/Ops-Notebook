#!/usr/bin/env bash
# C06-LAB18 reference solution: convert the two cron jobs to timer/service pairs, add a weekly user timer
# for brewops with linger, remove the cron file, and simulate a power-off over the nightly window.
#   sudo bash solution.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

u=/etc/systemd/system

# Step 3: the health check - monotonic schedule, every 5 minutes after the previous start.
cat >"$u/bb-health.service" <<'UNIT'
[Unit]
Description=Brewbase orders health check

[Service]
Type=oneshot
User=brewbase
ExecStart=/opt/brewbase-ops/bin/check-orders
SyslogIdentifier=bb-health
TimeoutStartSec=1min
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
UNIT
cat >"$u/bb-health.timer" <<'UNIT'
[Unit]
Description=Run the Brewbase health check every 5 minutes

[Timer]
OnBootSec=1min
OnUnitActiveSec=5min
AccuracySec=10s

[Install]
WantedBy=timers.target
UNIT

# Step 4: the nightly summary - calendar schedule, catch-up, random delay, limits.
cat >"$u/bb-nightly.service" <<'UNIT'
[Unit]
Description=Brewbase nightly log summary

[Service]
Type=oneshot
User=brewbase
ExecStart=/opt/brewbase-ops/bin/bb-nightly-summary
SyslogIdentifier=bb-nightly
TimeoutStartSec=20min
MemoryMax=128M
Nice=10
IOSchedulingClass=idle
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
UNIT
cat >"$u/bb-nightly.timer" <<'UNIT'
[Unit]
Description=Run the Brewbase nightly log summary at 02:30

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true
RandomizedDelaySec=15min

[Install]
WantedBy=timers.target
UNIT

systemd-analyze verify "$u"/bb-health.{service,timer} "$u"/bb-nightly.{service,timer}
systemctl daemon-reload
systemctl enable --now bb-health.timer bb-nightly.timer

# Step 5: run the nightly job once by hand, exactly as the timer would.
systemctl start bb-nightly.service

# Step 6: the old cron entries go in the same change.
rm -f /etc/cron.d/brewbase-ops

# Step 7: simulate a power-off over the nightly window: the stamp says the last run was two days ago.
systemctl stop bb-nightly.timer
touch -d '2 days ago' /var/lib/systemd/timers/stamp-bb-nightly.timer
systemctl start bb-nightly.timer

# Step 8: the weekly user timer for brewops, running without a login.
loginctl enable-linger brewops
uid=$(id -u brewops)
for _ in $(seq 1 30); do
  [[ -S /run/user/$uid/bus ]] && break
  sleep 0.5
done
ud=/home/brewops/.config/systemd/user
runuser -u brewops -- mkdir -p "$ud" /home/brewops/reports
runuser -u brewops -- tee "$ud/bb-weekly.service" >/dev/null <<'UNIT'
[Unit]
Description=Weekly Brewbase error report for brewops

[Service]
Type=oneshot
ExecStart=/opt/brewbase-ops/bin/bb-logs --level ERROR --format csv
StandardOutput=truncate:%h/reports/weekly-errors.csv
MemoryMax=128M
UNIT
runuser -u brewops -- tee "$ud/bb-weekly.timer" >/dev/null <<'UNIT'
[Unit]
Description=Weekly Brewbase error report, Mondays 07:00

[Timer]
OnCalendar=Mon *-*-* 07:00:00
Persistent=true

[Install]
WantedBy=timers.target
UNIT
as_brewops() { runuser -u brewops -- env XDG_RUNTIME_DIR="/run/user/$uid" "$@"; }
as_brewops systemctl --user daemon-reload
as_brewops systemctl --user enable --now bb-weekly.timer
as_brewops systemctl --user start bb-weekly.service

systemctl list-timers 'bb-*'
as_brewops systemctl --user list-timers
echo "solution: done"
