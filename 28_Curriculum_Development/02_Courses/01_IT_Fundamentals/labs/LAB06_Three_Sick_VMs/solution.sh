#!/usr/bin/env bash
# C01-LAB06 reference solution for the host-side faults (VirtualBox).
# A learner normally does this in the VM's Settings window; the commands below are the same changes.
# The disk-full fault in c01-patient-c is fixed inside the guest (see the message at the end).
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=vbox-common.sh
source ./vbox-common.sh
find_vboxmanage

want_mem=$(vm_info "$VM" memory)
want_cpus=$(vm_info "$VM" cpus)

power_off_gently() {
  local name=$1
  if [[ "$(vm_info "$name" VMState)" == "running" ]]; then
    echo "      asking $name to shut down (ACPI power button)"
    vbm controlvm "$name" acpipowerbutton
    if ! wait_for_poweroff "$name" 120; then
      echo "FAIL $name did not shut down within 120 s; shut it down from inside Ubuntu and run again" >&2
      exit 1
    fi
  fi
}

for p in "${PATIENTS[@]}"; do
  if ! vm_exists "$p"; then
    echo "FAIL $p not found (run setup.sh first)" >&2
    exit 1
  fi
  power_off_gently "$p"
  nic=$(vm_info "$p" nic1)
  if [[ "$nic" == "none" || "$nic" == "null" ]]; then
    echo "fix  $p: adapter 1 was '$nic', attaching it to NAT"
    vbm modifyvm "$p" --nic1=nat
  fi
  echo "fix  $p: cable connected; ${want_mem} MB RAM; ${want_cpus} vCPUs"
  vbm modifyvm "$p" --cable-connected1=on --memory="$want_mem" --cpus="$want_cpus"
done

cat <<'EOF'

Host-side settings restored. Inside c01-patient-c, free the disk:
  df -h /                                   # Use% 100%
  sudo du -xh --max-depth=1 /var | sort -h | tail -n 3
  ls -lh /var/log/brewbase-sync.log
  sudo rm /var/log/brewbase-sync.log
  df -h /                                   # Use% back to its normal value
EOF
