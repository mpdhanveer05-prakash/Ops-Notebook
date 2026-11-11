#!/usr/bin/env bash
# C01-LAB06 setup for VirtualBox hosts (Linux, Intel Mac, Windows with Git Bash).
# Creates three linked clones of the course VM from its "clean-install" snapshot and breaks two of them
# from the host side. The third clone's fault is applied inside the guest (printed at the end).
# The course VM itself is not changed.
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=vbox-common.sh
source ./vbox-common.sh
find_vboxmanage

if ! vm_exists "$VM"; then
  echo "FAIL VM '$VM' not found. Build it in C01-LAB05 first (or set C01_VM to its name)." >&2
  exit 1
fi
if ! has_snapshot "$VM" "$SNAP"; then
  echo "FAIL VM '$VM' has no snapshot called '$SNAP'. Take it as in C01-LAB05 step 10." >&2
  exit 1
fi

for p in "${PATIENTS[@]}"; do
  if vm_exists "$p"; then
    echo "skip  $p already exists (run cleanup.sh first for a fresh start)"
  else
    echo "clone $p (linked clone of $VM at snapshot $SNAP)"
    vbm clonevm "$VM" --snapshot="$SNAP" --options=link --name="$p" --register >/dev/null
  fi
done

# Faults can only be changed while a clone is powered off.
apply_fault() {
  local name=$1; shift
  if [[ "$(vm_info "$name" VMState)" != "poweroff" ]]; then
    echo "skip  fault for $name: VM is running (power it off and run setup.sh again)"
    return 0
  fi
  vbm modifyvm "$name" "$@"
}
apply_fault c01-patient-a --cable-connected1=off
apply_fault c01-patient-b --memory=1024 --cpus=1

cat <<'EOF'

Setup done. Three patients are waiting in VirtualBox Manager:

  c01-patient-a  "The internet stopped working. Firefox can't find any site."
  c01-patient-b  "Everything is incredibly slow. Opening Settings takes forever."
  c01-patient-c  "Software Updater says there isn't enough free disk space."

One more step for c01-patient-c (its fault lives inside the guest):
start c01-patient-c, log in, open Terminal and type this one line exactly:

  sudo fallocate -l "$(( $(df --output=avail -B1M / | tail -n 1) - 150 ))M" /var/log/brewbase-sync.log

Then shut c01-patient-c down. Diagnose each patient starting from its symptom only.
Run ./check.sh at any time; it reports what the host can see.
EOF
