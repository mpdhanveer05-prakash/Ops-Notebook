#!/usr/bin/env bash
# C02-LAB12 reference solution: persistent journal with a size limit, the eight answers found with journalctl
# filters, and a logrotate policy proven by a forced rotation. Run setup.sh first. Re-runs itself with sudo.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
J=/var/lib/c02-lab12/brewbase-day.journal
jc() { journalctl --file "$J" --no-pager -q "$@"; }
answer() { sed -i "s|^$1=.*|$1=$2|" "$here/answers.txt"; echo "$1=$2"; }

echo "== 1 persistent journal, at most 200M"
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nSystemMaxUse=200M\n' > /etc/systemd/journald.conf.d/50-c02-persistent.conf
systemctl restart systemd-journald
journalctl --flush
journalctl --disk-usage

echo "== 2 the eight answers"
answer q1 "$(jc -b -1 -o cat -g 'Failed with result' | sed 's/:.*//' | sort | uniq -c | sort -rn | awk 'NR == 1 {print $2}')"
answer q2 "$(journalctl --file "$J" --list-boots --no-pager | grep -cE '^ *-?[0-9]+ +[0-9a-f]{32}')"
answer q3 "$(TZ=UTC jc -t sshd -g 'Failed password' --since '2026-11-10 02:00:00' --until '2026-11-10 03:00:00' -o cat | wc -l)"
answer q4 "$(jc -t sshd -g 'Failed password' -o cat | sed -E 's/.* from ([0-9.]+) .*/\1/' | sort | uniq -c | sort -rn | awk 'NR == 1 {print $2}')"
answer q5 "$(jc -b -1 _TRANSPORT=kernel -p err -o cat | sed -n 's/.*Killed process \([0-9]*\).*/\1/p')"
answer q6 "$(jc _PID="$(sed -n 's/^q5=//p' "$here/answers.txt")" -o cat | sed -n 's/.*starting report \([^ ]*\).*/\1/p')"
answer q7 "$(jc -b -1 -u brewbase-orders.service -g 'Failed with result' -o short-iso --utc | head -n 1 | cut -c12-16)"
answer q8 "$(jc -b -1 -p err -o cat | wc -l)"

echo "== 3 logrotate policy for /var/log/brewbase/*.log"
cat > /etc/logrotate.d/brewbase <<'EOF'
# Brewbase application logs (C02-LAB12)
/var/log/brewbase/*.log {
    daily
    rotate 14
    compress
    missingok
    notifempty
    copytruncate
    su brewbase brewbase
}
EOF
logrotate -d /etc/logrotate.d/brewbase 2>&1 | tail -n 5
logrotate -f /etc/logrotate.d/brewbase
ls -l /var/log/brewbase
