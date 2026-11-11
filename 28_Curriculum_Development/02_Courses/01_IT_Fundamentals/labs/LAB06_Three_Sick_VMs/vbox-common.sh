#!/usr/bin/env bash
# Shared helpers for the C01-LAB06 VirtualBox scripts. Sourced, not run directly.
# Works on Linux, Intel macOS and Windows (Git Bash) hosts.

VM="${C01_VM:-c01-ubuntu}"                 # the course VM built in C01-LAB05
SNAP="${C01_SNAPSHOT:-clean-install}"      # its snapshot; the clones are linked to it
PATIENTS=(c01-patient-a c01-patient-b c01-patient-c)

find_vboxmanage() {
  if [[ -n "${VBOXMANAGE:-}" ]]; then
    VBM="$VBOXMANAGE"
  elif command -v VBoxManage >/dev/null 2>&1; then
    VBM="VBoxManage"
  elif [[ -x "/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" ]]; then
    VBM="/c/Program Files/Oracle/VirtualBox/VBoxManage.exe"
  elif [[ -x "/Applications/VirtualBox.app/Contents/MacOS/VBoxManage" ]]; then
    VBM="/Applications/VirtualBox.app/Contents/MacOS/VBoxManage"
  else
    echo "FAIL VBoxManage not found. Install VirtualBox 7.x, or set VBOXMANAGE to its full path." >&2
    exit 2
  fi
}

vbm() { "$VBM" "$@"; }

# vm_exists NAME -> exit 0 if VirtualBox knows a VM with exactly this name
vm_exists() {
  vbm list vms | tr -d '\r' | grep -q "^\"$1\" "
}

# vm_info NAME KEY -> value of KEY from 'showvminfo --machinereadable', quotes removed
vm_info() {
  vbm showvminfo "$1" --machinereadable | tr -d '\r' | sed -n "s/^$2=//p" | head -n 1 | tr -d '"'
}

# has_snapshot NAME SNAPSHOT -> exit 0 if the VM has a snapshot with that name (at any depth)
has_snapshot() {
  vbm snapshot "$1" list --machinereadable 2>/dev/null | tr -d '\r' | grep -Eq "^SnapshotName(-[0-9]+)*=\"$2\"$"
}

# wait_for_poweroff NAME SECONDS -> exit 0 once the VM reports poweroff (or aborted/saved)
wait_for_poweroff() {
  local name=$1 limit=$2 waited=0 state
  while (( waited < limit )); do
    state=$(vm_info "$name" VMState)
    case "$state" in poweroff|aborted|saved) return 0 ;; esac
    sleep 3
    waited=$(( waited + 3 ))
  done
  return 1
}
