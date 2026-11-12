#!/usr/bin/env bash
# C02-LAB12 setup: build a journal file with a day of synthetic Brewbase events (two boots) for journalctl
# questions, and create sample application logs in /var/log/brewbase for the logrotate part.
# Ubuntu 24.04 (also Rocky 9) with systemd. Needs root: re-runs itself with sudo. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab12
journal=$state/brewbase-day.journal

mkdir -p "$state"
if [[ ! -f $state/before ]]; then
  : > "$state/before"
  [[ -d /var/log/journal ]] && echo /var/log/journal >> "$state/before"
  [[ -e /var/log/brewbase ]] && echo /var/log/brewbase >> "$state/before"
  id brewbase >/dev/null 2>&1 && echo user:brewbase >> "$state/before"
  [[ -x /usr/lib/systemd/systemd-journal-remote || -x /lib/systemd/systemd-journal-remote ]] && echo journal-remote >> "$state/before"
  command -v logrotate >/dev/null && echo logrotate >> "$state/before"
fi

echo "== tools: systemd-journal-remote (to import the events) and logrotate"
if command -v apt-get >/dev/null; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q systemd-journal-remote logrotate python3
else
  dnf install -y -q systemd-journal-remote logrotate python3
fi
if ! grep -qx journal-remote "$state/before"; then
  # We only use the program, not its network listener or uploader.
  systemctl disable --now systemd-journal-remote.socket systemd-journal-remote.service \
    systemd-journal-upload.service >/dev/null 2>&1 || true
fi
remote=/usr/lib/systemd/systemd-journal-remote
[[ -x $remote ]] || remote=/lib/systemd/systemd-journal-remote

echo "== the synthetic journal: $journal"
python3 "$here/files/make_events.py" "$state/events.export"
rm -f "$journal"
"$remote" --split-mode=none --output="$journal" "$state/events.export"
chmod 0640 "$journal"
journalctl --file "$journal" --list-boots --no-pager

echo "== sample application logs in /var/log/brewbase"
id brewbase >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin brewbase
install -d -o brewbase -g brewbase -m 0750 /var/log/brewbase
for f in menu access; do
  log=/var/log/brewbase/$f.log
  rm -f "$log".*
  {
    echo "C02-LAB12 marker: first line of $f.log before rotation"
    for i in $(seq 1 200); do echo "2026-11-10T08:$(printf '%02d' $((i % 60))):00 INFO sample $f line $i"; done
  } > "$log"
  chown brewbase:brewbase "$log"; chmod 0640 "$log"
done
ls -l /var/log/brewbase

if [[ ! -f $here/answers.txt ]]; then
  printf '# C02-LAB12 answers: one value after each = sign (README lists the questions).\n' > "$here/answers.txt"
  for q in 1 2 3 4 5 6 7 8; do echo "q$q=" >> "$here/answers.txt"; done
  [[ -n ${SUDO_USER:-} ]] && chown "$SUDO_USER" "$here/answers.txt"
fi
echo "setup: ready. Query the journal with: sudo journalctl --file $journal ..."
