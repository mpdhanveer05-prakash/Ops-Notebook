#!/usr/bin/env bash
# C01-LAB18 setup: install a fresh, healthy brewbase-mini v2 service, prove it works, then break it.
# Ubuntu 24.04 with systemd (the course VM). Uses sudo (asks for your password).
#   bash setup.sh                       two faults chosen at random (run again for a new combination)
#   LAB18_FAULTS=port,db bash setup.sh  choose the faults (names: network disk stopped port db)
# In CI (CI=true) it applies the four faults that are safe on a CI runner: disk, stopped, port, db.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
v2="$here/../_shared/brewbase-mini/v2"
[[ -f "$v2/install.sh" ]] || { echo "ERROR: $v2 not found. Copy the whole labs folder, including _shared." >&2; exit 1; }
command -v curl >/dev/null || { echo "ERROR: curl is missing; install it first: sudo apt install -y curl" >&2; exit 1; }

echo "== Installing brewbase-mini v2 (a fresh install resets any earlier faults)"
sudo bash "$v2/install.sh"

echo "== Before the break: the menu page works"
curl -s http://127.0.0.1:8080/ | head -c 120 || true; echo " ..."

if [[ -n ${LAB18_FAULTS:-} ]]; then
  sudo env CI="${CI:-false}" bash "$v2/break.sh" --faults "$LAB18_FAULTS"
elif [[ ${CI:-false} == true ]]; then
  sudo env CI=true bash "$v2/break.sh" --faults disk,stopped,port,db
else
  sudo bash "$v2/break.sh"
fi

cat <<'EOF'

=== Ticket BB-2071 (Priority 1) ======================================================
"The menu page does not load. Customers at the counter screen see an error instead of
 the menu, and the host browser at http://127.0.0.1:8080/ (or http://<VM address>:8080/)
 fails too. We had a maintenance window last night. Please restore service and send us
 an incident note."
======================================================================================
Work through the layer checklist in C01-L18. Collect evidence before changing anything.
When the menu loads again from the host, run: bash check.sh
EOF
