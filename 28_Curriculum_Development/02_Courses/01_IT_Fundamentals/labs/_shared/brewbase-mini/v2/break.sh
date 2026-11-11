#!/usr/bin/env bash
# Break an installed brewbase-mini v2 on purpose, for troubleshooting practice (course C01, lab C01-LAB18).
#
#   sudo bash break.sh                      apply two faults chosen at random (re-run install.sh for a fresh start)
#   sudo bash break.sh --faults port,db     apply the faults you name (comma-separated)
#   bash break.sh --list                    list the fault names (no sudo needed, reveals nothing about a run)
#   sudo bash break.sh --reveal             show which faults the last run applied (only after your incident note!)
#
# The five faults, one per layer of the C01-L18 checklist:
#   network  guest networking switched off (virtual hardware / OS network layer); never chosen when CI=true
#   disk     the service's data disk filled to 100% by a leftover export file (OS / storage layer)
#   stopped  the service stopped and disabled, so it does not come back at boot (process layer)
#   port     the settings file changed to port 8081 (port layer)
#   db       the database file now owned by root and unreadable by the service (data layer)
set -euo pipefail

conf=/etc/brewbase-mini/brewbase.env
data=/var/lib/brewbase-mini
record=/root/brewbase-mini-faults.txt
all="network disk stopped port db"

if [[ ${1:-} == --list ]]; then echo "$all"; exit 0; fi
[[ $EUID -eq 0 ]] || { echo "ERROR: run me with sudo: sudo bash $0 $*" >&2; exit 1; }
if [[ ${1:-} == --reveal ]]; then cat "$record" 2>/dev/null || echo "no faults recorded"; exit 0; fi
[[ -f /etc/systemd/system/brewbase-mini.service ]] || { echo "ERROR: brewbase-mini v2 is not installed; run install.sh first" >&2; exit 1; }

# Which faults can this machine take? The network fault needs NetworkManager, and must never run in CI
# (switching off a CI runner's network would cut it off from the job).
possible="disk stopped port db"
if command -v nmcli >/dev/null 2>&1 && [[ ${CI:-false} != true ]]; then possible="network $possible"; fi

if [[ ${1:-} == --faults ]]; then
  chosen=$(tr ',' ' ' <<<"${2:?name the faults, for example --faults port,db}")
  for f in $chosen; do
    [[ " $possible " == *" $f "* ]] || { echo "ERROR: unknown or unavailable fault '$f' (available: $possible)" >&2; exit 1; }
  done
else
  chosen=$(tr ' ' '\n' <<<"$possible" | shuf -n 2 | tr '\n' ' ')
fi

systemctl stop brewbase-mini
for f in $chosen; do
  case $f in
    disk)    # a "temporary" export that was never cleaned up fills the data disk
             # (only the small data disk: never fill the VM's main disk)
             mountpoint -q "$data" || { echo "ERROR: $data is not mounted; re-run install.sh" >&2; exit 1; }
             mkdir -p "$data/export-tmp"
             dd if=/dev/zero of="$data/export-tmp/orders-export.tmp" bs=1M status=none 2>/dev/null || true
             sync ;;
    port)    sed -i 's/^BREWBASE_PORT=.*/BREWBASE_PORT=8081/' "$conf" ;;
    db)      # as if someone restored the database from a backup while working as root
             db=$(sed -n 's/^BREWBASE_DB=//p' "$conf")
             chown root:root "$db"
             chmod 600 "$db" ;;
    network) nmcli networking off ;;
    stopped) ;;  # applied below, after the others
  esac
done
if [[ " $chosen " == *" stopped "* ]]; then
  systemctl disable brewbase-mini 2>/dev/null
else
  systemctl start brewbase-mini || true
fi

{ echo "faults applied $(date '+%Y-%m-%d %H:%M'): $chosen"; } >"$record"
chmod 600 "$record"
n=$(wc -w <<<"$chosen")
echo "brewbase-mini has been broken with $n fault(s). Start from the symptom; 'sudo bash break.sh --reveal' shows them afterwards."
