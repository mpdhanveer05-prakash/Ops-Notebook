#!/usr/bin/env bash
# C06-LAB19 reference solution: fix each of the five faults at its cause and write the incident notes.
#   sudo bash solution.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# Jobs 1-3 (cron): an explicit PATH that includes /usr/local/bin, output captured in the journal,
# and the % in the date format escaped.
install -m 644 -o root -g root /dev/stdin /etc/cron.d/bb-lab19 <<'TAB'
# Brewbase nightly reports (C06-LAB19). The lab's test clock runs the "nightly" window every minute.
SHELL=/bin/bash
PATH=/usr/local/bin:/usr/bin:/bin
MAILTO=""
# m h dom mon dow user     command
* * * * * bbreport /opt/bb-lab19/bin/orders-report 2>&1 | logger -t bb-orders
* * * * * bbreport /opt/bb-lab19/bin/sales-report > /var/lib/bb-reports/sales-$(date +\%F).txt
* * * * * bbreport /opt/bb-lab19/bin/stock-report 2>&1 | logger -t bb-stock
TAB

# Job 3: the script finds its config relative to its own location, not the current directory.
install -m 755 "$here/files/fixed/stock-report" /opt/bb-lab19/bin/stock-report

# Job 4: enable the timer, not the service; remove the service's [Install] section.
systemctl disable bb-menu.service
sed -i '/^\[Install\]/,$d' /etc/systemd/system/bb-menu.service
systemctl daemon-reload
systemctl enable --now bb-menu.timer

# Job 5: linger, so bbreport's user manager (and its enabled timer) runs without a login.
loginctl enable-linger bbreport

# Incident notes (kept if you already wrote your own).
notes=$here/incident-notes.md
if [[ ! -e $notes ]]; then
  cat >"$notes" <<'NOTES'
# C06-LAB19 incident notes: none of last night's reports exist

## 1. orders.txt missing
- Outcome: B (started and failed).
- Evidence: `journalctl -u cron` shows `(bbreport) CMD (/opt/bb-lab19/bin/orders-report)` and `No MTA installed, discarding output`; reproduced with `env -i PATH=/usr/bin:/bin`: `bbcount: command not found`, exit 127.
- Cause: bbcount is in /usr/local/bin, which is not in cron's default PATH (/usr/bin:/bin).
- Fix: `PATH=/usr/local/bin:/usr/bin:/bin` in /etc/cron.d/bb-lab19; output now goes to `logger -t bb-orders`.

## 2. sales-YYYY-MM-DD.txt missing
- Outcome: B.
- Evidence: the CMD line in `journalctl -u cron` ends at `sales-$(date +`: the command was cut at the first %.
- Cause: unescaped % in the crontab line.
- Fix: `date +\%F` (escaped percent sign).

## 3. stock.txt missing
- Outcome: B.
- Evidence: CMD line present; with output captured, `stock-report: cannot read etc/stock.conf`; works only from /opt/bb-lab19.
- Cause: relative config path; cron's working directory is /home/bbreport.
- Fix: the script resolves the config from its own location (`$here/../etc/stock.conf`).

## 4. menu.txt missing
- Outcome: A (did not start).
- Evidence: `systemctl is-enabled bb-menu.service` = enabled, `bb-menu.timer` = disabled; `list-timers --all` shows NEXT `-`.
- Cause: the service was enabled instead of the timer.
- Fix: disabled the service, removed its [Install], `systemctl enable --now bb-menu.timer`.

## 5. stats.txt missing
- Outcome: A.
- Evidence: `loginctl show-user bbreport` says not logged in or lingering; no /var/lib/systemd/linger/bbreport; `user@UID.service` inactive.
- Cause: bbreport's user timer only runs while its user manager runs, i.e. while bbreport is logged in.
- Fix: `loginctl enable-linger bbreport`.
NOTES
fi
echo "solution: done; the next one-minute window should produce all five reports."
