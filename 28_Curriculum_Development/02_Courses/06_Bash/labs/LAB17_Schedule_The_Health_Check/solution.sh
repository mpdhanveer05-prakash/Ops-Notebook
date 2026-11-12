#!/usr/bin/env bash
# C06-LAB17 reference solution: the cron file a learner writes, then proof that both job lines work in
# cron's environment (each command is run as brewbase with cron's minimal environment).
#   sudo bash solution.sh            write the file and prove the commands (about 5 seconds)
#   sudo bash solution.sh --wait     also wait for cron itself to run the 5-minute job (up to 6 minutes)
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

cronfile=/etc/cron.d/brewbase-ops
path=/opt/brewbase-ops/bin:/usr/bin:/bin

# Step 3-4 of the README: the cron file. Name without a dot, root-owned, mode 644, newline at the end.
install -m 644 -o root -g root /dev/stdin "$cronfile" <<'TAB'
# brewbase-ops scheduled jobs (C06-LAB17). Output goes to the journal; see journalctl -t bb-health / -t bb-nightly.
SHELL=/bin/bash
PATH=/opt/brewbase-ops/bin:/usr/bin:/bin
MAILTO=""
# m   h  dom mon dow  user      command
*/5   *  *   *   *    brewbase  check-orders 2>&1 | logger -t bb-health
30    2  *   *   *    brewbase  bb-nightly-summary 2>&1 | logger -t bb-nightly
TAB
echo "solution: wrote $cronfile"

# Step 5: run each command exactly as cron would - as brewbase, empty environment, bash, cwd /.
as_cron() {
  (cd / && runuser -u brewbase -- env -i HOME=/nonexistent LOGNAME=brewbase SHELL=/bin/bash PATH="$path" \
    /bin/bash -c "$1")
}
as_cron 'check-orders 2>&1 | logger -t bb-health'
sleep 1
as_cron 'check-orders 2>&1 | logger -t bb-health'
as_cron 'bb-nightly-summary 2>&1 | logger -t bb-nightly'
echo "solution: ran both job commands in cron's environment"

if [[ ${1:-} == --wait ]]; then
  unit=cron
  [[ -e /usr/lib/systemd/system/crond.service ]] && unit=crond
  since=$(date '+%Y-%m-%d %H:%M:%S')
  echo "solution: waiting for cron to start check-orders (up to 6 minutes)..."
  for _ in $(seq 1 72); do
    if journalctl -u "$unit" --since "$since" -o cat 2>/dev/null | grep -q 'CMD (check-orders'; then
      echo "solution: cron ran the job:"
      journalctl -u "$unit" --since "$since" -o cat | grep 'CMD (check-orders' | tail -n 1
      exit 0
    fi
    sleep 5
  done
  echo "solution: cron did not start the job within 6 minutes" >&2
  exit 1
fi
