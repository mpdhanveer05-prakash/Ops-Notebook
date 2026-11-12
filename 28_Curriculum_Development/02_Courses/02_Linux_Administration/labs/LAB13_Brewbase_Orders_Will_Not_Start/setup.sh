#!/usr/bin/env bash
# C02-LAB13 setup: install a fresh, healthy brewbase-orders.service, prove it works, then break it.
# Ubuntu 24.04 (ubu1) or Rocky Linux 9 (rocky1). Needs root: re-runs itself with sudo.
#   bash setup.sh                       one fault chosen at random (run again for a new round)
#   LAB13_FAULT=port bash setup.sh      choose the fault: exec envfile port logdir dropin startlimit
#   LAB13_FAULT=all bash setup.sh       all six at once (what CI does; also a hard final round)
#   bash setup.sh --reveal              after your round: show which fault(s) were applied
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo env LAB13_FAULT="${LAB13_FAULT:-}" CI="${CI:-false}" bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-orders-lab
faults_file=$state/lab13-faults
all=(exec envfile port logdir dropin startlimit)

if [[ ${1:-} == --reveal ]]; then
  [[ -f $faults_file ]] || { echo "No fault recorded: run setup.sh first."; exit 1; }
  echo "Fault(s) applied in this round: $(cat "$faults_file")"
  exit 0
fi

for tool in python3 curl ss systemctl; do
  command -v "$tool" >/dev/null || { echo "setup.sh: $tool is missing; install it first" >&2; exit 1; }
done

echo "== Installing a fresh brewbase-orders (any earlier fault is reset)"
bash "$here/files/install.sh"

choice=${LAB13_FAULT:-}
[[ -z $choice && ${CI:-false} == true ]] && choice=all
if [[ -z $choice ]]; then
  choice=${all[RANDOM % ${#all[@]}]}
fi
if [[ $choice == all ]]; then faults=("${all[@]}"); else IFS=, read -r -a faults <<< "$choice"; fi

unit=/etc/systemd/system/brewbase-orders.service
envf=/etc/brewbase/orders.env
for f in "${faults[@]}"; do
  case $f in
    exec)        # the unit was copied from a server where Python lives in /usr/local/bin
      sed -i 's#^ExecStart=/usr/bin/python3#ExecStart=/usr/local/bin/python3#' "$unit" ;;
    envfile)     # a tidy-up renamed the settings file
      mv "$envf" "$envf.old" ;;
    port)        # somebody's forgotten debug web server holds port 3000
      systemd-run --quiet --unit=orders-debug --uid=nobody \
        python3 -m http.server 3000 --bind 127.0.0.1 --directory /usr/share/doc
      sleep 1 ;;
    logdir)      # a restore from backup reset the log directory to root ownership
      chown root:root /var/log/brewbase
      chmod 0755 /var/log/brewbase ;;
    dropin)      # a debugging drop-in that adds a second ExecStart= without clearing the first
      printf '%s\n' '# Added while chasing ticket BB-2188: run Python in development mode.' '[Service]' \
        'ExecStart=/usr/bin/python3 -X dev /opt/brewbase/orders_api.py' \
        > /etc/systemd/system/brewbase-orders.service.d/20-debug.conf ;;
    startlimit)  # an "explanatory" comment added at the end of a settings line
      file=$envf; [[ -f $file ]] || file=$envf.old
      sed -i 's/^ORDERS_LOG_LEVEL=.*/ORDERS_LOG_LEVEL=info   # was debug until BB-2190/' "$file" ;;
    *) echo "setup.sh: unknown fault '$f' (use: ${all[*]} or all)" >&2; exit 1 ;;
  esac
done
(IFS=,; echo "${faults[*]}") > "$faults_file"
chmod 600 "$faults_file"

systemctl daemon-reload
systemctl restart brewbase-orders.service >/dev/null 2>&1 || true
echo "== Waiting 15 seconds for systemd to settle (restarts, rate limits) ..."
sleep 15

cat <<'EOF'

=== Ticket BB-2201 (Priority 2) =======================================================
"After last night's maintenance the orders API health check fails:
   curl http://127.0.0.1:3000/healthz  ->  no answer
 Please get brewbase-orders running again, without restoring a snapshot, and send an
 incident note (symptom, evidence, cause, fix, prevention)."
=======================================================================================
Follow the routine in C02-L13 (status, journal, configuration, reproduce, dependencies,
fix, verify). When the health check answers, run: bash check.sh
After writing your note: bash setup.sh --reveal
EOF
